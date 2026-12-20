import 'dart:async';
import 'dart:io';
import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:path/path.dart' as p;
import 'package:qr_flutter/qr_flutter.dart';

import '../app/app_scope.dart';
import '../models/media_models.dart';
import '../models/youtube_result.dart';
import '../services/sync_pair.dart';
import '../services/sync_service.dart';
import '../services/youtube_audio_service.dart';
import '../state/app_state.dart';
import '../theme/aura_theme.dart';
import '../utils/youtube_selection.dart';
import '../widgets/aura_mark.dart';


String _fmt(Duration d) {
  final int total = d.inSeconds < 0 ? 0 : d.inSeconds;
  final int h = total ~/ 3600;
  final int m = (total % 3600) ~/ 60;
  final int s = total % 60;
  if (h > 0) return '$h:${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  return '$m:${s.toString().padLeft(2, '0')}';
}

String _tracksLabel(int n) => n == 1 ? '1 pista' : '$n pistas';

/// Mantiene una clave real por línea de letra.
/// Asignar `keys.length = n` rellena con `null` y rompe `List<GlobalKey>`.
List<GlobalKey> ensureLyricLineKeys(List<GlobalKey> keys, int count) {
  while (keys.length > count) {
    keys.removeLast();
  }
  while (keys.length < count) {
    keys.add(GlobalKey());
  }
  return keys;
}

String _speedLabel(double r) =>
    r == r.roundToDouble() ? r.toStringAsFixed(0) : r.toString();

String _djLabel(String mode) {
  switch (mode) {
    case 'chill':
      return 'Chill';
    case 'energia':
      return 'Energía';
    case 'enfoque':
      return 'Enfoque';
    case 'noche':
      return 'Noche';
    case 'off':
      return 'Off';
    default:
      return mode;
  }
}

String _normSearch(String s) {
  String out = s.toLowerCase().trim();
  const Map<String, String> map = <String, String>{
    'á': 'a', 'à': 'a', 'ä': 'a', 'â': 'a', 'ã': 'a',
    'é': 'e', 'è': 'e', 'ë': 'e', 'ê': 'e',
    'í': 'i', 'ì': 'i', 'ï': 'i', 'î': 'i',
    'ó': 'o', 'ò': 'o', 'ö': 'o', 'ô': 'o', 'õ': 'o',
    'ú': 'u', 'ù': 'u', 'ü': 'u', 'û': 'u',
    'ñ': 'n', 'ç': 'c',
  };
  map.forEach((k, v) { out = out.replaceAll(k, v); });
  out = out.replaceAll(RegExp(r'\s+'), ' ');
  return out;
}
class HomeShell extends StatefulWidget {
  const HomeShell({super.key});
  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _index = 0;
  String _filter = 'Todo';
  String _query = '';
  String _searchBy = 'Todo';
  bool _consentPrompted = false;

  AuraSection get _section => auraSections[_index];
  Color get _hue => _section.hue;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _promptDownloadConsentOnce());
  }

  Future<void> _promptDownloadConsentOnce() async {
    if (!mounted || _consentPrompted) return;
    final AppState app = AppScope.read(context);
    if (app.downloadConsentAccepted) return;
    _consentPrompted = true;
    final bool ok = await _confirmDownloadPermission(context);
    if (ok) {
      await app.acceptDownloadConsent();
    }
  }

  void _go(int i) => setState(() => _index = i);

  void _openNowPlaying(AppState app) {
    if (app.current == null) return;
    // Quita el foco de la barra de búsqueda para que el teclado no reaparezca
    // al cerrar la pantalla completa.
    FocusManager.instance.primaryFocus?.unfocus();
    showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Cerrar',
      barrierColor: Colors.transparent,
      transitionDuration: const Duration(milliseconds: 260),
      pageBuilder:
          (BuildContext context, Animation<double> a, Animation<double> b) {
            return AnimatedBuilder(
              animation: app,
              builder: (BuildContext context, _) {
                final Track? t = app.current;
                if (t == null) return const SizedBox.shrink();
                return _NowPlayingScreen(
                  track: t,
                  playing: app.playing,
                  position: app.position,
                  duration: app.duration,
                  hue: _hue,
                  volume: app.volume,
                  showLyrics: app.showLyrics,
                  onToggleLyrics: () => app.setShowLyrics(!app.showLyrics),
                  onToggle: app.togglePlay,
                  onSeek: (double v) => app.seekFraction(v),
                  onNext: app.next,
                  onPrev: app.prev,
                  onVolume: app.setVolume,
                  onClose: () {
                    FocusManager.instance.primaryFocus?.unfocus();
                    Navigator.of(context).pop();
                  },
                );
              },
            );
          },
      transitionBuilder:
          (
            BuildContext context,
            Animation<double> a,
            Animation<double> b,
            Widget child,
          ) {
            final CurvedAnimation curved = CurvedAnimation(
              parent: a,
              curve: Curves.easeOutCubic,
              reverseCurve: Curves.easeInCubic,
            );
            return FadeTransition(
              opacity: curved,
              child: SlideTransition(
                position: Tween<Offset>(
                  begin: const Offset(0, 0.04),
                  end: Offset.zero,
                ).animate(curved),
                child: child,
              ),
            );
          },
    );
  }

  Future<bool> _confirmDownloadPermission(BuildContext context) async {
    bool confirm = false;
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) {
        return StatefulBuilder(builder: (BuildContext context, StateSetter setLocal) {
          return AlertDialog(
            backgroundColor: AuraColors.surface,
            title: const Text('Permiso para descargar', style: TextStyle(color: AuraColors.text, fontWeight: FontWeight.w700)),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                const Text('Descarga/convierte solo contenido propio o con permiso. Respeta los términos de la fuente. No uses esto para evadir DRM ni protección.', style: TextStyle(color: AuraColors.muted, fontSize: 12, height: 1.45)),
                const SizedBox(height: 10),
                Row(children: <Widget>[
                  Checkbox(value: confirm, activeColor: AuraColors.teal, onChanged: (bool? v) => setLocal(() => confirm = v ?? false)),
                  const Expanded(child: Text('Tengo permiso para descargar este contenido y respetaré los términos de la fuente.', style: TextStyle(color: AuraColors.muted, fontSize: 11))),
                ]),
              ],
            ),
            actions: <Widget>[
              TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancelar')),
              FilledButton(onPressed: confirm ? () => Navigator.pop(context, true) : null, child: const Text('Aceptar y continuar')),
            ],
          );
        });
      },
    );
    return ok == true;
  }

  Future<void> _showDirectDownload(BuildContext context, AppState app) async {
    final TextEditingController urlC = TextEditingController();
    final bool? go = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        backgroundColor: AuraColors.surface,
        title: const Text('Descargar desde enlace', style: TextStyle(color: AuraColors.text, fontWeight: FontWeight.w700)),
        content: SizedBox(
          width: 520,
          child: TextField(
            controller: urlC,
            autofocus: true,
            decoration: const InputDecoration(labelText: 'Enlace http/https'),
          ),
        ),
        actions: <Widget>[
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Descargar')),
        ],
      ),
    );
    if (go != true || !mounted) return;
    final String url = urlC.text.trim();
    if (url.isEmpty) return;
    final bool isYt = YoutubeAudioService.looksLikeYoutubeUrl(url);
    if (isYt) {
      app.setYoutubeQuery(url);
      if (mounted) setState(() => _index = 1);
      return;
    }
    if (!app.downloadConsentAccepted) {
      final BuildContext ctx = context;
      // ignore: use_build_context_synchronously
      final bool ok = await _confirmDownloadPermission(ctx);
      if (!ok || !ctx.mounted || !mounted) return;
      await app.acceptDownloadConsent();
    }
    if (!mounted) return;
    await app.startDownload(url, confirmedPermission: true);
    if (mounted) setState(() => _index = 2);
  }

  Future<void> _showYoutubeDownload(
    BuildContext context,
    AppState app,
    List<YoutubeAudioResult> items,
  ) async {
    if (items.isEmpty) return;
    final YoutubeAudioResult item = items.first;
    final bool multiple = items.length > 1;
    String fmt = app.defaultConvertFormat;
    final TextEditingController titleC = TextEditingController(text: item.title);
    final TextEditingController artistC = TextEditingController(text: item.author);
    const List<String> formats = <String>['mp3', 'm4a', 'wav', 'flac', 'aac', 'ogg'];
    await showDialog<void>(
      context: context,
      builder: (BuildContext context) {
        return StatefulBuilder(
          builder: (BuildContext context, StateSetter setLocal) {
            return AlertDialog(
              backgroundColor: AuraColors.surface,
              title: Text(
                multiple
                    ? 'Descargar ${items.length} vídeos de YouTube'
                    : 'Descargar desde YouTube',
                style: const TextStyle(color: AuraColors.text, fontWeight: FontWeight.w700),
              ),
              content: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      if (multiple)
                        SizedBox(
                          height: 180,
                          child: ListView.separated(
                            itemCount: items.length,
                            separatorBuilder: (_, _) => const Divider(height: 1, color: AuraColors.line),
                            itemBuilder: (context, i) => Padding(
                              padding: const EdgeInsets.symmetric(vertical: 6),
                              child: Text(
                                '${i + 1}. ${items[i].author} - ${items[i].title}',
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(color: AuraColors.text, fontSize: 12),
                              ),
                            ),
                          ),
                        )
                      else
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            ClipRRect(
                              borderRadius: BorderRadius.circular(10),
                              child: (Uri.tryParse(item.thumbnailUrl)?.hasAuthority ?? false)
                                  ? Image.network(item.thumbnailUrl, width: 96, height: 72, fit: BoxFit.cover,
                                      errorBuilder: (context, error, stackTrace) => Container(width: 96, height: 72, color: AuraColors.surface2, child: const Icon(Icons.music_note_rounded, color: AuraColors.muted)))
                                  : Container(width: 96, height: 72, color: AuraColors.surface2, child: const Icon(Icons.music_note_rounded, color: AuraColors.muted)),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
                                Text(item.title, maxLines: 3, overflow: TextOverflow.ellipsis, style: const TextStyle(color: AuraColors.text, fontWeight: FontWeight.w700)),
                                const SizedBox(height: 4),
                                Text('${item.author} • ${item.durationLabel}', style: const TextStyle(color: AuraColors.muted, fontSize: 12)),
                              ]),
                            ),
                          ],
                        ),
                      const SizedBox(height: 12),
                      if (!multiple) ...<Widget>[
                        TextField(controller: titleC, decoration: const InputDecoration(labelText: 'Título')),
                        const SizedBox(height: 8),
                        TextField(controller: artistC, decoration: const InputDecoration(labelText: 'Artista')),
                        const SizedBox(height: 12),
                      ],
                      const Text('Formato de salida', style: TextStyle(color: AuraColors.muted, fontSize: 12)),
                      const SizedBox(height: 8),
                      Wrap(spacing: 8, runSpacing: 8, children: <Widget>[
                        for (final String f in formats)
                          ChoiceChip(
                            label: Text(f.toUpperCase()),
                            selected: fmt == f,
                            onSelected: (_) => setLocal(() => fmt = f),
                            selectedColor: AuraColors.teal.withValues(alpha: 0.2),
                            labelStyle: TextStyle(color: fmt == f ? AuraColors.teal : AuraColors.muted, fontWeight: FontWeight.w700),
                            backgroundColor: AuraColors.surface2,
                            side: BorderSide(color: fmt == f ? AuraColors.teal : AuraColors.line),
                          ),
                      ]),
                      const SizedBox(height: 10),
                      Text(
                        multiple
                            ? 'Se descargarán y convertirán los ${items.length} vídeos seleccionados, uno por uno, con sus metadatos y portada cuando el formato lo soporte.'
                            : 'Se descargará el audio, se convertirá y se incrustarán tags/metadatos y portada cuando el formato lo soporte.',
                        style: const TextStyle(color: AuraColors.muted2, fontSize: 11, height: 1.4),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        app.downloadConsentAccepted
                            ? 'Permiso ya confirmado para esta app (solo contenido propio o con permiso).'
                            : 'Solo la primera vez deberás confirmar permiso y términos de la fuente.',
                        style: const TextStyle(color: AuraColors.muted, fontSize: 11),
                      ),
                    ],
                  ),
                ),
              ),
              actions: <Widget>[
                TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
                FilledButton.icon(
                  onPressed: () async {
                    if (!app.downloadConsentAccepted) {
                      final bool ok = await _confirmDownloadPermission(context);
                      if (!ok) return;
                      await app.acceptDownloadConsent();
                    }
                    if (!context.mounted) return;
                    Navigator.pop(context);
                    if (mounted) setState(() => _index = 2);
                    for (final YoutubeAudioResult chosen in items) {
                      final YoutubeAudioResult target = multiple
                          ? chosen
                          : YoutubeAudioResult(
                              id: item.id,
                              title: titleC.text.trim().isEmpty ? item.title : titleC.text.trim(),
                              author: artistC.text.trim().isEmpty ? item.author : artistC.text.trim(),
                              duration: item.duration,
                              thumbnailUrl: item.thumbnailUrl,
                              url: item.url,
                            );
                      await app.downloadYoutubeAudio(target, confirmedPermission: true, targetFormat: fmt);
                    }
                  },
                  icon: const Icon(Icons.download_rounded, size: 18),
                  label: Text(multiple ? 'Descargar todos' : 'Descargar y convertir'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Future<void> _showConvert(AppState app, Track t) async {
    String fmt = app.defaultConvertFormat;
    final TextEditingController titleC = TextEditingController(text: t.title);
    final TextEditingController artistC = TextEditingController(text: t.artist);
    final TextEditingController albumC = TextEditingController(text: t.album);
    const List<String> formats = <String>['mp3', 'm4a', 'wav', 'flac', 'aac', 'ogg'];
    await showDialog<void>(
      context: context,
      builder: (BuildContext context) {
        return StatefulBuilder(
          builder: (BuildContext context, StateSetter setLocal) {
            return AlertDialog(
              backgroundColor: AuraColors.surface,
              title: Text('Convertir "${t.title}"', style: const TextStyle(color: AuraColors.text, fontWeight: FontWeight.w700, fontSize: 16)),
              content: SingleChildScrollView(
                child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
                  Text('Origen: ${t.format} · ${t.localPath == null ? t.title : p.basename(t.localPath!)}', style: const TextStyle(color: AuraColors.muted, fontSize: 12)),
                  const SizedBox(height: 10),
                  Wrap(spacing: 8, runSpacing: 8, children: <Widget>[
                    for (final String f in formats)
                      ChoiceChip(
                        label: Text(f.toUpperCase()),
                        selected: fmt == f,
                        onSelected: (_) => setLocal(() => fmt = f),
                        selectedColor: AuraColors.teal.withValues(alpha: 0.2),
                        labelStyle: TextStyle(color: fmt == f ? AuraColors.teal : AuraColors.muted, fontWeight: FontWeight.w700),
                        backgroundColor: AuraColors.surface2,
                        side: BorderSide(color: fmt == f ? AuraColors.teal : AuraColors.line),
                      ),
                  ]),
                  const SizedBox(height: 12),
                  TextField(controller: titleC, decoration: const InputDecoration(labelText: 'Título (metadato)', isDense: true)),
                  const SizedBox(height: 8),
                  TextField(controller: artistC, decoration: const InputDecoration(labelText: 'Artista', isDense: true)),
                  const SizedBox(height: 8),
                  TextField(controller: albumC, decoration: const InputDecoration(labelText: 'Álbum', isDense: true)),
                  const SizedBox(height: 10),
                  Text(
                    Platform.isAndroid
                        ? 'La conversión usa el FFmpeg integrado en la app.'
                        : 'Requiere FFmpeg instalado (o ffmpeg.exe junto a la app).',
                    style: const TextStyle(color: AuraColors.muted2, fontSize: 11),
                  ),
                ]),
              ),
              actions: <Widget>[
                TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
                FilledButton(
                  onPressed: () {
                    Navigator.pop(context);
                    app.convertTrack(t, fmt, title: titleC.text.trim(), artist: artistC.text.trim(), album: albumC.text.trim());
                    setState(() => _index = 2);
                  },
                  child: const Text('Convertir'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final AppState app = AppScope.of(context);
    final Size size = MediaQuery.sizeOf(context);
    final bool wide = size.width >= 980;
    final bool showPanel = size.width >= 1260;
    // Con el teclado abierto durante una búsqueda, cada píxel cuenta: ocultamos
    // la mini barra para que la lista de resultados no quede reducida.
    final bool hidePlayerBar = _index == 1 &&
        _query.trim().isNotEmpty &&
        MediaQuery.viewInsetsOf(context).bottom > 0;
    final Widget content = AnimatedSwitcher(
      duration: const Duration(milliseconds: 220),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeOutCubic,
      child: _page(app, showPanel),
    );

    return Scaffold(
      body: Stack(
        children: <Widget>[
          Container(decoration: BoxDecoration(gradient: LinearGradient(colors: <Color>[Color(0xFF101827), AuraColors.bg, Color(0xFF070A10)], begin: Alignment.topLeft, end: Alignment.bottomRight))),
          if (app.auroraEnabled) ...<Widget>[
            Positioned(top: -120, left: -40, child: _GlowOrb(color: _hue.withValues(alpha: 0.22), size: 320)),
            Positioned(top: 120, right: 120, child: _GlowOrb(color: AuraColors.indigo.withValues(alpha: 0.12), size: 260)),
            Positioned(bottom: 80, left: 260, child: _GlowOrb(color: AuraColors.amber.withValues(alpha: 0.08), size: 220)),
          ],
          SafeArea(
            child: Column(
              children: <Widget>[
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(wide ? 12 : 8, wide ? 10 : 6, wide ? 12 : 8, 0),
                    child: Row(
                      children: <Widget>[
                        if (wide) ...<Widget>[_SideRail(index: _index, onSelect: _go, app: app), const SizedBox(width: 10)],
                        Expanded(
                          child: Column(
                            children: <Widget>[
                              _TopBar(hue: _hue, wide: wide, query: _query, searchBy: _searchBy,
                                onQuery: (String v) { setState(() { _query = v; _index = 1; }); app.setYoutubeQuery(v); },
                                onSearchBy: (String v) => setState(() { _searchBy = v; _index = 1; }),
                                onImport: () => app.importFiles(), onScan: () => app.scanFolder()),
                              if (app.busyMessage != null || app.error != null) ...<Widget>[
                                const SizedBox(height: 10),
                                _StatusBanner(message: app.error ?? app.busyMessage!, isError: app.error != null, onClose: app.clearMessages),
                              ],
                              const SizedBox(height: 10),
                              Expanded(
                                child: Row(
                                  children: <Widget>[
                                    Expanded(child: content),
                                    if (showPanel) ...<Widget>[
                                      const SizedBox(width: 10),
                                      SizedBox(width: 300, child: _NowPlayingPanel(app: app, hue: _hue, onExpand: () => _openNowPlaying(app), onConvert: () { final t = app.current; if (t != null) _showConvert(app, t); })),
                                    ],
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                if (!hidePlayerBar)
                  _PlayerBar(app: app, hue: _hue, onExpand: () => _openNowPlaying(app)),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: wide ? null : _MobileNav(index: _index, onSelect: _go),
    );
  }

  Widget _page(AppState app, bool showPanel) {
    final Key k = ValueKey<String>('${_index}_${_filter}_$_query');
    switch (_index) {
      case 0:
        return _HomePage(
          key: k,
          hue: _hue,
          app: app,
          onPlay: (Track t) => app.playTrack(t, contextList: app.tracks),
          onGo: _go,
          onImport: () => app.importFiles(),
          onCreateList: () => _createPlaylistDialog(context, app),
          onScan: () => app.scanFolder(),
        );
      case 1:
        return _LibraryPage(
          key: k,
          hue: _hue,
          app: app,
          filter: _filter,
          query: _query,
          searchBy: _searchBy,
          onFilter: (String f) => setState(() => _filter = f),
          onPlay: (Track t, List<Track> list) =>
              app.playTrack(t, contextList: list),
          onConvert: (Track t) => _showConvert(app, t),
          onDownloadYoutube: (List<YoutubeAudioResult> items) =>
              _showYoutubeDownload(context, app, items),
        );
      case 2:
        return _QueuePage(
          key: k,
          hue: _hue,
          app: app,
          onDownloadUrl: () => _showDirectDownload(context, app),
        );
      case 3:
        return _SettingsPage(key: k, hue: _hue, app: app);
      default:
        return _HomePage(
          key: k,
          hue: _hue,
          app: app,
          onPlay: (Track t) => app.playTrack(t, contextList: app.tracks),
          onGo: _go,
          onImport: () => app.importFiles(),
          onCreateList: () => _createPlaylistDialog(context, app),
          onScan: () => app.scanFolder(),
        );
    }
  }
}

/* ================= SIDE RAIL ================= */
class _SideRail extends StatelessWidget {
  const _SideRail({
    required this.index,
    required this.onSelect,
    required this.app,
  });
  final int index;
  final ValueChanged<int> onSelect;
  final AppState app;
  @override
  Widget build(BuildContext context) {
    return Container(
      width: 210,
      padding: const EdgeInsets.fromLTRB(12, 14, 12, 12),
      decoration: BoxDecoration(
        color: AuraColors.surface.withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(AuraRadii.xl),
        border: Border.all(color: AuraColors.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const Row(
            children: <Widget>[
              AuraMark(size: 36, showGlow: true),
              SizedBox(width: 10),
              Expanded(
                child: Text(
                  'AuraMedia',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: AuraColors.text,
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.4,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          const Padding(
            padding: EdgeInsets.only(left: 2),
            child: Text(
              'Tu audio, en un solo lugar',
              style: TextStyle(color: AuraColors.muted2, fontSize: 11),
            ),
          ),
          const SizedBox(height: 26),
          for (int i = 0; i < auraSections.length; i++)
            _NavItem(
              section: auraSections[i],
              selected: index == i,
              onTap: () => onSelect(i),
            ),
          const Spacer(),
          _StorageCard(app: app),
        ],
      ),
    );
  }
}

class _NavItem extends StatefulWidget {
  const _NavItem({
    required this.section,
    required this.selected,
    required this.onTap,
  });
  final AuraSection section;
  final bool selected;
  final VoidCallback onTap;
  @override
  State<_NavItem> createState() => _NavItemState();
}

class _NavItemState extends State<_NavItem> {
  bool _hover = false;
  @override
  Widget build(BuildContext context) {
    final Color hue = widget.section.hue;
    final bool on = widget.selected;
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: MouseRegion(
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
            decoration: BoxDecoration(
              color: on
                  ? hue.withValues(alpha: 0.14)
                  : (_hover ? AuraColors.surface2 : Colors.transparent),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: on ? hue.withValues(alpha: 0.35) : Colors.transparent,
              ),
            ),
            child: Row(
              children: <Widget>[
                Icon(
                  widget.section.icon,
                  size: 20,
                  color: on
                      ? hue
                      : (_hover ? AuraColors.text : AuraColors.muted),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    widget.section.label,
                    style: TextStyle(
                      color: on
                          ? AuraColors.text
                          : (_hover ? AuraColors.text : AuraColors.muted),
                      fontSize: 14,
                      fontWeight: on ? FontWeight.w700 : FontWeight.w500,
                    ),
                  ),
                ),
                if (on)
                  Container(
                    width: 6,
                    height: 6,
                    decoration: BoxDecoration(
                      color: hue,
                      shape: BoxShape.circle,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _StorageCard extends StatelessWidget {
  const _StorageCard({required this.app});
  final AppState app;
  @override
  Widget build(BuildContext context) {
    final int count = app.tracks.length;
    final int favs = app.tracks.where((Track t) => t.isFavorite).length;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AuraColors.surface2,
        borderRadius: BorderRadius.circular(AuraRadii.md),
        border: Border.all(color: AuraColors.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const Row(
            children: <Widget>[
              Icon(Icons.folder_rounded, size: 16, color: AuraColors.muted),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Tu biblioteca',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: AuraColors.text,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            '${_tracksLabel(count)} · ${favs == 1 ? '1 favorita' : '$favs favoritas'}',
            style: const TextStyle(color: AuraColors.muted2, fontSize: 11),
          ),
          const SizedBox(height: 6),
          Text(
            app.downloadDir.isEmpty
                ? 'Carpeta no configurada'
                : app.downloadDir,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: AuraColors.muted2, fontSize: 10),
          ),
        ],
      ),
    );
  }
}

/* ================= TOP BAR ================= */
class _TopBar extends StatelessWidget {
  const _TopBar({
    required this.hue,
    required this.wide,
    required this.query,
    required this.searchBy,
    required this.onQuery,
    required this.onSearchBy,
    required this.onImport,
    required this.onScan,
  });
  final Color hue;
  final bool wide;
  final String query;
  final String searchBy;
  final ValueChanged<String> onQuery;
  final ValueChanged<String> onSearchBy;
  final VoidCallback onImport;
  final VoidCallback onScan;
  @override
  Widget build(BuildContext context) {
    final bool compact = !wide;
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints c) {
        final bool narrow = c.maxWidth < 520;
        final Widget search = _SearchPill(
          hue: hue,
          query: query,
          onChanged: onQuery,
          searchBy: searchBy,
          onSearchBy: onSearchBy,
        );
        final List<Widget> actions = <Widget>[
          if (wide)
            _ActionGhost(
              icon: Icons.create_new_folder_rounded,
              label: 'Escanear carpeta',
              onTap: onScan,
            ),
          if (wide) const SizedBox(width: 8),
          if (compact)
            IconButton(
              tooltip: 'Importar',
              onPressed: onImport,
              icon: const Icon(Icons.add_rounded),
            )
          else
            _ActionGhost(
              icon: Icons.add_rounded,
              label: 'Importar',
              onTap: onImport,
            ),
        ];
        if (narrow) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              search,
              const SizedBox(height: 10),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(children: actions),
              ),
            ],
          );
        }
        return Row(
          children: <Widget>[
            Expanded(child: search),
            const SizedBox(width: 8),
            ...actions,
          ],
        );
      },
    );
  }
}

class _SearchPill extends StatefulWidget {
  const _SearchPill({
    required this.hue,
    required this.query,
    required this.onChanged,
    required this.searchBy,
    required this.onSearchBy,
  });
  final Color hue;
  final String query;
  final String searchBy;
  final ValueChanged<String> onChanged;
  final ValueChanged<String> onSearchBy;
  @override
  State<_SearchPill> createState() => _SearchPillState();
}

class _SearchPillState extends State<_SearchPill> {
  bool _focus = false;
  late final TextEditingController _c = TextEditingController(
    text: widget.query,
  );
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Focus(
      onFocusChange: (bool v) => setState(() => _focus = v),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        height: 44,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(
          color: AuraColors.surface.withValues(alpha: 0.8),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: _focus
                ? widget.hue.withValues(alpha: 0.55)
                : AuraColors.line,
          ),
        ),
        child: Row(
          children: <Widget>[
            Icon(
              Icons.search_rounded,
              size: 20,
              color: _focus ? widget.hue : AuraColors.muted2,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: TextField(
                controller: _c,
                onChanged: widget.onChanged,
                style: const TextStyle(color: AuraColors.text, fontSize: 13),
                decoration: InputDecoration(
                  border: InputBorder.none,
                  isDense: true,
                  hintText: widget.searchBy == 'Artista'
                      ? 'Buscar artista en YouTube...'
                      : widget.searchBy == 'Título'
                      ? 'Buscar título en YouTube...'
                      : 'Buscar artista/título en YouTube...',
                  hintStyle: const TextStyle(
                    color: AuraColors.muted2,
                    fontSize: 13,
                  ),
                ),
              ),
            ),
            PopupMenuButton<String>(
              tooltip: 'Buscar por',
              initialValue: widget.searchBy,
              onSelected: widget.onSearchBy,
              color: AuraColors.surface,
              itemBuilder: (BuildContext context) =>
                  const <PopupMenuEntry<String>>[
                    PopupMenuItem<String>(
                      value: 'Todo',
                      child: Text(
                        'Artista / Título',
                        style: TextStyle(color: AuraColors.text),
                      ),
                    ),
                    PopupMenuItem<String>(
                      value: 'Artista',
                      child: Text(
                        'Solo artista',
                        style: TextStyle(color: AuraColors.text),
                      ),
                    ),
                    PopupMenuItem<String>(
                      value: 'Título',
                      child: Text(
                        'Solo título',
                        style: TextStyle(color: AuraColors.text),
                      ),
                    ),
                  ],
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                decoration: BoxDecoration(
                  color: AuraColors.surface2,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: AuraColors.line),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Text(
                      widget.searchBy,
                      style: const TextStyle(
                        color: AuraColors.muted,
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(width: 2),
                    const Icon(
                      Icons.expand_more_rounded,
                      size: 14,
                      color: AuraColors.muted2,
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 8),
            if (_c.text.isNotEmpty)
              GestureDetector(
                onTap: () {
                  _c.clear();
                  widget.onChanged('');
                  setState(() {});
                },
                child: const Icon(
                  Icons.close_rounded,
                  size: 16,
                  color: AuraColors.muted2,
                ),
              )
            else
              const _Kbd(label: 'Ctrl K'),
          ],
        ),
      ),
    );
  }
}

class _Kbd extends StatelessWidget {
  const _Kbd({required this.label});
  final String label;
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: AuraColors.surface2,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: AuraColors.line),
      ),
      child: Text(
        label,
        style: const TextStyle(
          color: AuraColors.muted2,
          fontSize: 10,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class _ActionGhost extends StatefulWidget {
  const _ActionGhost({
    required this.icon,
    required this.label,
    required this.onTap,
  });
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  @override
  State<_ActionGhost> createState() => _ActionGhostState();
}

class _ActionGhostState extends State<_ActionGhost> {
  bool _hover = false;
  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: _hover ? AuraColors.surface2 : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: _hover ? AuraColors.lineStrong : AuraColors.line,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(
                widget.icon,
                size: 18,
                color: _hover ? AuraColors.text : AuraColors.muted,
              ),
              const SizedBox(width: 8),
              Text(
                widget.label,
                style: TextStyle(
                  color: _hover ? AuraColors.text : AuraColors.muted,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/* ================= HOME ================= */
class _HomePage extends StatelessWidget {
  const _HomePage({
    super.key,
    required this.hue,
    required this.app,
    required this.onPlay,
    required this.onGo,
    required this.onImport,
    required this.onCreateList,
    required this.onScan,
  });
  final Color hue;
  final AppState app;
  final ValueChanged<Track> onPlay;
  final ValueChanged<int> onGo;
  final VoidCallback onImport;
  final VoidCallback onCreateList;
  final VoidCallback onScan;
  @override
  Widget build(BuildContext context) {
    final List<Track> recent = app.tracks.take(6).toList();
    return ListView(
      padding: const EdgeInsets.only(bottom: 6),
      children: <Widget>[
        _HeroCard(
          hue: hue,
          app: app,
          onCreateList: onCreateList,
          onImport: onImport,
        ),
        const SizedBox(height: 14),
        _QuickActions(
          hue: hue,
          onImport: onImport,
          onScan: onScan,
          onQueue: () => onGo(2),
        ),
        if (app.recentTracks().isNotEmpty) ...<Widget>[
          const SizedBox(height: 16),
          _SectionHead(title: 'Continuar escuchando', subtitle: 'Retoma donde te quedaste'),
          const SizedBox(height: 10),
          _RecentGrid(tracks: app.recentTracks(limit: 6), hue: hue, onPlay: (t) => onPlay(t)),
        ],
        const SizedBox(height: 16),
        Row(
          children: <Widget>[
            const Expanded(
              child: _SectionHead(
                title: 'Recientes',
                subtitle: 'Tus últimas pistas agregadas',
              ),
            ),
            if (app.tracks.isNotEmpty)
              TextButton(
                onPressed: () => onGo(1),
                child: const Text('Ver biblioteca'),
              ),
          ],
        ),
        const SizedBox(height: 10),
        if (recent.isEmpty)
          _EmptyCard(
            icon: Icons.library_music_rounded,
            hue: hue,
            title: 'Tu biblioteca está vacía',
            message: 'Importa archivos o escanea una carpeta para empezar a escuchar.',
            action: 'Importar música',
            onAction: onImport,
          )
        else
          _RecentGrid(tracks: recent, hue: hue, onPlay: onPlay),
        const SizedBox(height: 16),
        LayoutBuilder(
          builder: (BuildContext context, BoxConstraints c) {
            final bool stack = c.maxWidth < 860;
            final Widget playlists = _PlaylistsBlock(
              app: app,
              onOpen: () => onGo(1),
            );
            final Widget queue = _QueuePreview(
              hue: hue,
              app: app,
              onOpen: () => onGo(2),
            );
            if (stack) {
              return Column(
                children: <Widget>[
                  playlists,
                  const SizedBox(height: 12),
                  queue,
                ],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Expanded(flex: 5, child: playlists),
                const SizedBox(width: 12),
                Expanded(flex: 4, child: queue),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _HeroCard extends StatelessWidget {
  const _HeroCard({
    required this.hue,
    required this.app,
    required this.onCreateList,
    required this.onImport,
  });
  final Color hue;
  final AppState app;
  final VoidCallback onCreateList;
  final VoidCallback onImport;

  @override
  Widget build(BuildContext context) {
    final Track? featured = app.current ?? (app.recentTracks().isNotEmpty ? app.recentTracks().first : (app.tracks.isNotEmpty ? app.tracks.first : null));
    final int running = app.jobs.where((MediaJob j) => j.state == JobState.running || j.state == JobState.queued).length;
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: hue.withValues(alpha: 0.28)),
        gradient: LinearGradient(
          colors: <Color>[hue.withValues(alpha: 0.26), const Color(0xFF1A2340).withValues(alpha: 0.92), AuraColors.surface.withValues(alpha: 0.72)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        boxShadow: <BoxShadow>[BoxShadow(color: hue.withValues(alpha: 0.12), blurRadius: 40, offset: const Offset(0, 18))],
      ),
      child: LayoutBuilder(builder: (BuildContext context, BoxConstraints c) {
        final bool narrow = c.maxWidth < 860;
        final Widget left = Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
          Wrap(spacing: 8, runSpacing: 8, children: <Widget>[
            _HeroBadge(label: 'AURA WAVE • PERSONAL', hue: hue),
            if (running > 0) _HeroBadge(label: '$running EN COLA', hue: AuraColors.amber),
          ]),
          const SizedBox(height: 14),
          const Text('Tu música.\nTu ritmo.', style: TextStyle(color: AuraColors.text, fontSize: 42, fontWeight: FontWeight.w800, height: 1.0, letterSpacing: -1.4)),
          const SizedBox(height: 10),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: const Text('Reproduce, organiza y convierte tu audio local con una experiencia premium, privada y en español.', style: TextStyle(color: AuraColors.muted, fontSize: 14, height: 1.6)),
          ),
          const SizedBox(height: 18),
          Wrap(spacing: 10, runSpacing: 10, children: <Widget>[
            FilledButton.icon(onPressed: onCreateList, icon: const Icon(Icons.auto_awesome_rounded, size: 18), label: const Text('Nueva lista'), style: FilledButton.styleFrom(backgroundColor: hue, foregroundColor: const Color(0xFF091114), padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14))),
            OutlinedButton.icon(onPressed: onImport, icon: const Icon(Icons.add_rounded, size: 18), label: const Text('Importar archivos'), style: OutlinedButton.styleFrom(foregroundColor: AuraColors.text, side: const BorderSide(color: AuraColors.lineStrong), padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14))),
          ]),
          const SizedBox(height: 18),
          Wrap(spacing: 10, runSpacing: 10, children: <Widget>[
            _MiniStat(label: 'Pistas', value: '${app.tracks.length}', icon: Icons.library_music_rounded, hue: hue),
            _MiniStat(label: 'Listas', value: '${app.playlists.length}', icon: Icons.queue_music_rounded, hue: AuraColors.indigo),
            _MiniStat(label: 'En cola', value: '$running', icon: Icons.bolt_rounded, hue: AuraColors.amber),
          ]),
        ]);

        final Widget right = _FeaturedCard(track: featured, hue: hue, onPlay: featured == null ? null : () => app.playTrack(featured, contextList: app.tracks.isNotEmpty ? app.tracks : <Track>[featured]));
        if (narrow) return Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[left, const SizedBox(height: 16), right]);
        return Row(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[Expanded(flex: 6, child: left), const SizedBox(width: 18), Expanded(flex: 4, child: right)]);
      }),
    );
  }
}

class _HeroBadge extends StatelessWidget {
  const _HeroBadge({required this.label, required this.hue});
  final String label; final Color hue;
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(color: hue.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(999), border: Border.all(color: hue.withValues(alpha: 0.35))),
      child: Text(label, style: TextStyle(color: hue, fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: 1.0)),
    );
  }
}

class _FeaturedCard extends StatelessWidget {
  const _FeaturedCard({required this.track, required this.hue, required this.onPlay});
  final Track? track; final Color hue; final VoidCallback? onPlay;
  @override
  Widget build(BuildContext context) {
    final Track? t = track;
    final String? art = t?.artworkPath;
    final bool hasArt = art != null && art.isNotEmpty && File(art).existsSync();
    return Container(
      height: 280,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: AuraColors.lineStrong),
        gradient: LinearGradient(colors: <Color>[hue.withValues(alpha: 0.35), const Color(0xFF121A2A)], begin: Alignment.topLeft, end: Alignment.bottomRight),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(children: <Widget>[
        if (hasArt)
          Positioned.fill(child: Image.file(File(art), fit: BoxFit.cover, errorBuilder: (context, error, stackTrace) => const SizedBox.shrink())),
        Positioned.fill(child: DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(colors: <Color>[Colors.black.withValues(alpha: 0.10), Colors.black.withValues(alpha: 0.72)], begin: Alignment.topCenter, end: Alignment.bottomCenter)))),
        Positioned(right: -20, top: -20, child: Container(width: 140, height: 140, decoration: BoxDecoration(shape: BoxShape.circle, color: hue.withValues(alpha: 0.20)))),
        Padding(
          padding: const EdgeInsets.all(18),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
            Row(children: <Widget>[
              Container(padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5), decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.25), borderRadius: BorderRadius.circular(999), border: Border.all(color: Colors.white.withValues(alpha: 0.12))), child: const Text('LISTO PARA SONAR', style: TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.w800, letterSpacing: 0.8))),
              const Spacer(),
              if (t != null) IconButton(onPressed: onPlay, icon: const Icon(Icons.play_circle_fill_rounded), color: Colors.white, iconSize: 42, tooltip: 'Reproducir'),
            ]),
            const SizedBox(height: 18),
            const Spacer(),
            Text(t?.title ?? 'Importa tu primera canción', maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w800, height: 1.1)),
            const SizedBox(height: 6),
            Text(t == null ? 'Tu biblioteca privada, con sonido premium.' : '${t.artist} • ${t.album}', maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: Colors.white.withValues(alpha: 0.82), fontSize: 12, height: 1.4)),
            const SizedBox(height: 12),
            if (t != null) Wrap(spacing: 8, children: <Widget>[_GlassPill(label: t.format), _GlassPill(label: t.duration > Duration.zero ? t.durationLabel : 'LOCAL')]),
          ]),
        ),
      ]),
    );
  }
}

class _GlassPill extends StatelessWidget {
  const _GlassPill({required this.label});
  final String label;
  @override
  Widget build(BuildContext context) {
    return Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4), decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(999), border: Border.all(color: Colors.white.withValues(alpha: 0.14))), child: Text(label, style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w700)));
  }
}

class _MiniStat extends StatelessWidget {
  const _MiniStat({required this.label, required this.value, required this.icon, required this.hue});
  final String label;
  final String value;
  final IconData icon;
  final Color hue;
  @override
  Widget build(BuildContext context) {
    return Container(
      width: 130,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: AuraColors.bg.withValues(alpha: 0.24), borderRadius: BorderRadius.circular(16), border: Border.all(color: AuraColors.line)),
      child: Row(children: <Widget>[
        Container(width: 36, height: 36, decoration: BoxDecoration(color: hue.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(10)), child: Icon(icon, color: hue, size: 18)),
        const SizedBox(width: 10),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
          Text(value, style: const TextStyle(color: AuraColors.text, fontSize: 18, fontWeight: FontWeight.w800)),
          Text(label, style: const TextStyle(color: AuraColors.muted, fontSize: 11)),
        ])),
      ]),
    );
  }
}

class _QuickActions extends StatelessWidget {
  const _QuickActions({required this.hue, required this.onImport, required this.onScan, required this.onQueue});
  final Color hue;
  final VoidCallback onImport;
  final VoidCallback onScan;
  final VoidCallback onQueue;
  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (BuildContext context, BoxConstraints c) {
      final double w = c.maxWidth;
      final int cols = w >= 980 ? 4 : (w >= 560 ? 2 : 1);
      final double tileW = (w - (cols - 1) * 12) / cols;
      final List<Widget> tiles = <Widget>[
        _QuickActionTile(width: tileW, hue: hue, icon: Icons.file_open_rounded, title: 'Importar archivos', subtitle: 'Agrega audio desde tu equipo', onTap: onImport),
        _QuickActionTile(width: tileW, hue: AuraColors.indigo, icon: Icons.folder_open_rounded, title: 'Escanear carpeta', subtitle: 'Indexa una carpeta completa', onTap: onScan),
        _QuickActionTile(width: tileW, hue: AuraColors.green, icon: Icons.downloading_rounded, title: 'Ver cola', subtitle: 'Progreso y conversiones', onTap: onQueue),
        _QuickActionTile(width: tileW, hue: AuraColors.amber, icon: Icons.auto_awesome_rounded, title: 'Tu DJ local', subtitle: 'Mezcla tu biblioteca por ambiente', onTap: () { final a = AppScope.read(context); a.setDjMode(a.djMode == 'off' ? 'energia' : a.djMode); a.playDj(); }),
      ];
      return Wrap(spacing: 12, runSpacing: 12, children: tiles);
    });
  }
}

class _QuickActionTile extends StatefulWidget {
  const _QuickActionTile({
    required this.width,
    required this.hue,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });
  final double width;
  final Color hue;
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  @override
  State<_QuickActionTile> createState() => _QuickActionTileState();
}

class _QuickActionTileState extends State<_QuickActionTile> {
  bool _hover = false;
  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 130),
          width: widget.width,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: _hover
                ? widget.hue.withValues(alpha: 0.10)
                : AuraColors.surface.withValues(alpha: 0.55),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: _hover
                  ? widget.hue.withValues(alpha: 0.45)
                  : AuraColors.line,
            ),
          ),
          child: Row(
            children: <Widget>[
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: widget.hue.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(widget.icon, color: widget.hue, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      widget.title,
                      style: const TextStyle(
                        color: AuraColors.text,
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      widget.subtitle,
                      style: const TextStyle(
                        color: AuraColors.muted2,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SectionHead extends StatelessWidget {
  const _SectionHead({required this.title, required this.subtitle});
  final String title;
  final String subtitle;
  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          title,
          style: const TextStyle(
            color: AuraColors.text,
            fontSize: 16,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.2,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          subtitle,
          style: const TextStyle(color: AuraColors.muted2, fontSize: 11),
        ),
      ],
    );
  }
}

class _EmptyCard extends StatelessWidget {
  const _EmptyCard({
    required this.icon,
    required this.hue,
    required this.title,
    required this.message,
    required this.action,
    required this.onAction,
  });
  final IconData icon;
  final Color hue;
  final String title;
  final String message;
  final String action;
  final VoidCallback onAction;
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AuraColors.surface.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(AuraRadii.lg),
        border: Border.all(color: AuraColors.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: hue.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(icon, color: hue),
          ),
          const SizedBox(height: 12),
          Text(
            title,
            style: const TextStyle(
              color: AuraColors.text,
              fontSize: 16,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            message,
            style: const TextStyle(
              color: AuraColors.muted,
              fontSize: 13,
              height: 1.6,
            ),
          ),
          const SizedBox(height: 14),
          FilledButton(
            onPressed: onAction,
            style: FilledButton.styleFrom(
              backgroundColor: hue,
              foregroundColor: const Color(0xFF091114),
            ),
            child: Text(action),
          ),
        ],
      ),
    );
  }
}

class _RecentGrid extends StatelessWidget {
  const _RecentGrid({required this.tracks, required this.hue, required this.onPlay});
  final List<Track> tracks;
  final Color hue;
  final ValueChanged<Track> onPlay;
  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 214,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: tracks.length,
        separatorBuilder: (context, index) => const SizedBox(width: 12),
        itemBuilder: (BuildContext context, int i) => SizedBox(width: 168, child: _TrackCard(track: tracks[i], hue: hue, onTap: () => onPlay(tracks[i]))),
      ),
    );
  }
}

class _TrackCard extends StatefulWidget {
  const _TrackCard({required this.track, required this.hue, required this.onTap});
  final Track track; final Color hue; final VoidCallback onTap;
  @override
  State<_TrackCard> createState() => _TrackCardState();
}

class _TrackCardState extends State<_TrackCard> {
  bool _hover = false;
  @override
  Widget build(BuildContext context) {
    final Track t = widget.track;
    final String? art = t.artworkPath;
    final bool hasArt = art != null && art.isNotEmpty && File(art).existsSync();
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: _hover ? AuraColors.surface2 : AuraColors.surface.withValues(alpha: 0.62),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: _hover ? widget.hue.withValues(alpha: 0.45) : AuraColors.line),
            boxShadow: _hover ? <BoxShadow>[BoxShadow(color: widget.hue.withValues(alpha: 0.10), blurRadius: 22, offset: const Offset(0, 10))] : const <BoxShadow>[],
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
            Expanded(
              child: Container(
                width: double.infinity,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(14),
                  gradient: LinearGradient(colors: <Color>[widget.hue.withValues(alpha: 0.45), const Color(0xFF1A2231)], begin: Alignment.topLeft, end: Alignment.bottomRight),
                ),
                clipBehavior: Clip.antiAlias,
                child: Stack(fit: StackFit.expand, children: <Widget>[
                  if (hasArt)
                    Image.file(File(art), fit: BoxFit.cover, errorBuilder: (context, error, stackTrace) => const SizedBox.shrink())
                  else
                    Center(child: Icon(t.kind == MediaKind.podcast ? Icons.mic_rounded : Icons.music_note_rounded, color: Colors.white.withValues(alpha: 0.9), size: 38)),
                  Positioned.fill(child: DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(colors: <Color>[Colors.transparent, Colors.black.withValues(alpha: 0.45)], begin: Alignment.topCenter, end: Alignment.bottomCenter)))),
                  Positioned(right: 8, bottom: 8, child: AnimatedOpacity(opacity: _hover ? 1 : 0.85, duration: const Duration(milliseconds: 120), child: Container(width: 34, height: 34, decoration: BoxDecoration(color: widget.hue, shape: BoxShape.circle), child: const Icon(Icons.play_arrow_rounded, color: Color(0xFF091114), size: 20)))),
                ]),
              ),
            ),
            const SizedBox(height: 10),
            Text(t.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: AuraColors.text, fontSize: 13, fontWeight: FontWeight.w700)),
            const SizedBox(height: 3),
            Text(t.artist, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: AuraColors.muted, fontSize: 11)),
            const SizedBox(height: 8),
            Row(children: <Widget>[
              _Pill(label: t.format, hue: widget.hue),
              const Spacer(),
              Text(t.duration > Duration.zero ? t.durationLabel : '--:--', style: const TextStyle(color: AuraColors.muted2, fontSize: 10)),
            ]),
          ]),
        ),
      ),
    );
  }
}

class _CoverArt extends StatelessWidget {
  const _CoverArt({required this.track, required this.hue, this.size = 52});
  final Track track;
  final Color hue;
  final double size;
  @override
  Widget build(BuildContext context) {
    final String? art = track.artworkPath;
    final bool hasArt = art != null && art.isNotEmpty && File(art).existsSync();
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        gradient: LinearGradient(
          colors: <Color>[hue.withValues(alpha: 0.55), AuraColors.surface3],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        border: Border.all(color: AuraColors.line),
      ),
      clipBehavior: Clip.antiAlias,
      child: hasArt
          ? Image.file(
              File(art),
              fit: BoxFit.cover,
              errorBuilder: (context, error, stackTrace) => Icon(
                _iconFor(track.kind),
                color: Colors.white.withValues(alpha: 0.9),
                size: size * 0.42,
              ),
            )
          : Icon(
              _iconFor(track.kind),
              color: Colors.white.withValues(alpha: 0.9),
              size: size * 0.42,
            ),
    );
  }

  IconData _iconFor(MediaKind k) {
    switch (k) {
      case MediaKind.music:
        return Icons.music_note_rounded;
      case MediaKind.podcast:
        return Icons.mic_rounded;
      case MediaKind.recording:
        return Icons.graphic_eq_rounded;
    }
  }
}

class _Pill extends StatelessWidget {
  const _Pill({required this.label, required this.hue});
  final String label;
  final Color hue;
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: hue.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: hue,
          fontSize: 9,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.4,
        ),
      ),
    );
  }
}

class _PlaylistsBlock extends StatelessWidget {
  const _PlaylistsBlock({required this.app, required this.onOpen});
  final AppState app;
  final VoidCallback onOpen;
  @override
  Widget build(BuildContext context) {
    final List<PlaylistCard> pls = app.playlists;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AuraColors.surface.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(AuraRadii.lg),
        border: Border.all(color: AuraColors.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          LayoutBuilder(
            builder: (BuildContext context, BoxConstraints c) {
              final bool narrow = c.maxWidth < 420;
              final Widget actions = Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  TextButton(
                    onPressed: () =>
                        _createPlaylistDialog(context, AppScope.read(context)),
                    child: const Text('Nueva'),
                  ),
                  TextButton(onPressed: onOpen, child: const Text('Ver')),
                ],
              );
              if (narrow) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    const _SectionHead(
                      title: 'Listas',
                      subtitle: 'Organiza tu audio a tu manera',
                    ),
                    Align(alignment: Alignment.centerLeft, child: actions),
                  ],
                );
              }
              return Row(
                children: <Widget>[
                  const Expanded(
                    child: _SectionHead(
                      title: 'Listas',
                      subtitle: 'Organiza tu audio a tu manera',
                    ),
                  ),
                  actions,
                ],
              );
            },
          ),
          const SizedBox(height: 10),
          for (int i = 0; i < pls.length; i++) ...<Widget>[
            _PlaylistRow(card: pls[i], hue: _hueForIndex(pls[i].accentIndex), onTap: () => _playCardTracks(context, pls[i])),
            if (i != pls.length - 1) const Divider(height: 14),
          ],
          if (app.smartPlaylists().any((p)=>p.count>0)) ...<Widget>[
            const SizedBox(height: 12),
            const Text('Inteligentes', style: TextStyle(color: AuraColors.muted2, fontSize: 11, fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            for (final p in app.smartPlaylists().where((p)=>p.count>0)) ...<Widget>[
              _PlaylistRow(card: p, hue: _hueForIndex(p.accentIndex), onTap: () => _playCardTracks(context, p)),
              const Divider(height: 14),
            ],
          ],
        ],
      ),
    );
  }
}

Color _hueForIndex(int i) {
  final List<Color> h = <Color>[
    AuraColors.teal,
    AuraColors.indigo,
    AuraColors.amber,
    AuraColors.green,
    AuraColors.rose,
  ];
  return h[i % h.length];
}

class _PlaylistRow extends StatelessWidget {
  const _PlaylistRow({required this.card, required this.hue, this.onTap});
  final PlaylistCard card;
  final Color hue;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    final row = Row(
      children: <Widget>[
        Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: hue.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(Icons.queue_music_rounded, color: hue, size: 20),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                card.name,
                style: const TextStyle(
                  color: AuraColors.text,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                '${_tracksLabel(card.count)} · ${card.description}',
                style: const TextStyle(color: AuraColors.muted2, fontSize: 11),
              ),
            ],
          ),
        ),
      ],
    );
    return onTap == null ? row : InkWell(onTap: onTap, borderRadius: BorderRadius.circular(10), child: row);
  }
}

class _QueuePreview extends StatelessWidget {
  const _QueuePreview({
    required this.hue,
    required this.app,
    required this.onOpen,
  });
  final Color hue;
  final AppState app;
  final VoidCallback onOpen;
  @override
  Widget build(BuildContext context) {
    final List<MediaJob> jobs = app.jobs.take(4).toList();
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AuraColors.surface.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(AuraRadii.lg),
        border: Border.all(color: AuraColors.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              const Expanded(
                child: _SectionHead(
                  title: 'Cola de trabajo',
                  subtitle: 'Descargas y conversiones',
                ),
              ),
              TextButton(onPressed: onOpen, child: const Text('Abrir')),
            ],
          ),
          const SizedBox(height: 10),
          if (jobs.isEmpty)
            const Text(
              'No hay trabajos en cola. Descarga o convierte un audio.',
              style: TextStyle(
                color: AuraColors.muted,
                fontSize: 12,
                height: 1.5,
              ),
            )
          else
            for (final MediaJob j in jobs)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _JobMiniRow(job: j),
              ),
        ],
      ),
    );
  }
}

class _JobMiniRow extends StatelessWidget {
  const _JobMiniRow({required this.job});
  final MediaJob job;
  @override
  Widget build(BuildContext context) {
    final Color c = _jobColor(job.state);
    return Row(
      children: <Widget>[
        Icon(
          job.type == JobType.download
              ? Icons.download_rounded
              : Icons.sync_alt_rounded,
          size: 16,
          color: c,
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                job.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: AuraColors.text,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 4),
              LinearProgressIndicator(
                value: job.state == JobState.running
                    ? (job.progress > 0 ? job.progress : null)
                    : job.progress,
                minHeight: 3,
                backgroundColor: AuraColors.surface3,
                color: c,
                borderRadius: BorderRadius.circular(99),
              ),
            ],
          ),
        ),
        const SizedBox(width: 10),
        Text(
          job.stateLabel,
          style: TextStyle(color: c, fontSize: 10, fontWeight: FontWeight.w700),
        ),
      ],
    );
  }
}

Color _jobColor(JobState s) {
  switch (s) {
    case JobState.queued:
      return AuraColors.muted2;
    case JobState.running:
      return AuraColors.amber;
    case JobState.done:
      return AuraColors.green;
    case JobState.failed:
      return AuraColors.rose;
    case JobState.canceled:
      return AuraColors.muted2;
  }
}

/* ================= LIBRARY ================= */
class _LibraryPage extends StatelessWidget {
  const _LibraryPage({
    super.key,
    required this.hue,
    required this.app,
    required this.filter,
    required this.query,
    required this.searchBy,
    required this.onFilter,
    required this.onPlay,
    required this.onConvert,
    required this.onDownloadYoutube,
  });
  final Color hue;
  final AppState app;
  final String filter;
  final String query;
  final String searchBy;
  final ValueChanged<String> onFilter;
  final void Function(Track, List<Track>) onPlay;
  final ValueChanged<Track> onConvert;
  final ValueChanged<List<YoutubeAudioResult>> onDownloadYoutube;
  @override
  Widget build(BuildContext context) {
    final String q = _normSearch(query);
    final List<Track> items = app.tracks.where((Track t) {
      final bool byFilter =
          filter == 'Todo' ||
          (filter == 'Música' && t.kind == MediaKind.music) ||
          (filter == 'Podcasts' && t.kind == MediaKind.podcast) ||
          (filter == 'Grabaciones' && t.kind == MediaKind.recording) ||
          (filter == 'Favoritas' && t.isFavorite);
      final String title = _normSearch(t.title);
      final String artist = _normSearch(t.artist);
      final String album = _normSearch(t.album);
      final bool byQuery =
          q.isEmpty ||
          (searchBy == 'Artista'
              ? artist.contains(q)
              : searchBy == 'Título'
              ? title.contains(q)
              : (title.contains(q) || artist.contains(q) || album.contains(q)));
      return byFilter && byQuery;
    }).toList();
    final List<String> filters = const <String>[
      'Todo',
      'Música',
      'Podcasts',
      'Grabaciones',
      'Favoritas',
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        if (q.isEmpty) ...<Widget>[
        LayoutBuilder(
          builder: (BuildContext context, BoxConstraints c) {
            final bool narrow = c.maxWidth < 560;
            final Widget action = TextButton.icon(
              onPressed: () => _createPlaylistDialog(context, app),
              icon: const Icon(Icons.playlist_add_rounded, size: 18),
              label: Text(narrow ? 'Lista' : 'Nueva lista'),
            );
            final Widget count = Text(
              _tracksLabel(items.length),
              style: const TextStyle(color: AuraColors.muted2, fontSize: 12),
            );
            if (narrow) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  const _SectionHead(
                    title: 'Biblioteca',
                    subtitle: 'Todo tu audio local, listo para sonar',
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: <Widget>[
                      count,
                      const Spacer(),
                      Flexible(
                        child: Align(
                          alignment: Alignment.centerRight,
                          child: action,
                        ),
                      ),
                    ],
                  ),
                ],
              );
            }
            return Row(
              children: <Widget>[
                const Expanded(
                  child: _SectionHead(
                    title: 'Biblioteca',
                    subtitle: 'Todo tu audio local, listo para sonar',
                  ),
                ),
                count,
                const SizedBox(width: 8),
                action,
              ],
            );
          },
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: <Widget>[
            for (final String f in filters)
              _FilterChip(
                label: f,
                selected: filter == f,
                hue: hue,
                onTap: () => onFilter(f),
              ),
            ActionChip(
              avatar: Icon(Icons.queue_music_rounded, size: 16, color: hue),
              label: const Text('Listas'),
              onPressed: () => _showPlaylistsSheet(context, app, hue, onPlay),
              backgroundColor: AuraColors.surface,
              side: const BorderSide(color: AuraColors.line),
              labelStyle: const TextStyle(color: AuraColors.muted, fontSize: 12, fontWeight: FontWeight.w600),
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            ),
          ],
        ),
        ],
        const SizedBox(height: 12),
        Expanded(
          child: q.isNotEmpty
              ? _YoutubeSearchView(
                  hue: hue,
                  app: app,
                  query: query,
                  searchBy: searchBy,
                  localItems: items,
                  onDownload: onDownloadYoutube,
                  onPlayLocal: onPlay,
                  onConvertLocal: onConvert,
                )
              : ListView(
                  children: <Widget>[
                    if (items.isEmpty)
                      _EmptyCard(
                        icon: Icons.library_music_rounded,
                        hue: hue,
                        title: 'No hay pistas aquí',
                        message:
                            'Importa archivos o escanea una carpeta para construir tu biblioteca.',
                        action: 'Importar música',
                        onAction: () => app.importFiles(),
                      )
                    else
                      for (int i = 0; i < items.length; i++) ...<Widget>[
                        Builder(
                          builder: (BuildContext context) {
                            final Track t = items[i];
                            final bool active = app.current?.id == t.id;
                            return Padding(
                              padding: EdgeInsets.only(
                                bottom: i == items.length - 1 ? 0 : 8,
                              ),
                              child: _LibraryRow(
                                track: t,
                                hue: hue,
                                active: active,
                                playing: active && app.playing,
                                onPlay: () => onPlay(t, items),
                                onFav: () => app.toggleFavorite(t.id),
                                onConvert: () => onConvert(t),
                                onDelete: () => app.deleteTrack(t.id),
                              ),
                            );
                          },
                        ),
                      ],
                  ],
                ),
        ),
      ],
    );
  }
}

class _YoutubeSearchView extends StatefulWidget {
  const _YoutubeSearchView({
    required this.hue,
    required this.app,
    required this.query,
    required this.searchBy,
    required this.localItems,
    required this.onDownload,
    required this.onPlayLocal,
    required this.onConvertLocal,
  });
  final Color hue;
  final AppState app;
  final String query;
  final String searchBy;
  final List<Track> localItems;
  final ValueChanged<List<YoutubeAudioResult>> onDownload;
  final void Function(Track, List<Track>) onPlayLocal;
  final ValueChanged<Track> onConvertLocal;

  @override
  State<_YoutubeSearchView> createState() => _YoutubeSearchViewState();
}

class _YoutubeSearchViewState extends State<_YoutubeSearchView> {
  final Set<String> _selectedIds = <String>{};
  bool _showLocal = false;

  void _toggle(YoutubeAudioResult r) {
    setState(() {
      if (!_selectedIds.add(r.id)) _selectedIds.remove(r.id);
    });
  }

  void _toggleAll(List<YoutubeAudioResult> results) {
    final Set<String> next = toggleYoutubeSelection(_selectedIds, results);
    setState(() {
      _selectedIds
        ..clear()
        ..addAll(next);
    });
  }

  @override
  Widget build(BuildContext context) {
    final Color hue = widget.hue;
    final AppState app = widget.app;
    final String q = widget.query.trim();
    final List<YoutubeAudioResult> results = _filterYoutube(app.ytResults, q, widget.searchBy);
    final List<YoutubeAudioResult> selected = results
        .where((YoutubeAudioResult r) => _selectedIds.contains(r.id))
        .toList(growable: false);
    final bool allSelected = results.isNotEmpty && selected.length == results.length;
    final bool narrow = MediaQuery.sizeOf(context).width < 700;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Container(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          decoration: BoxDecoration(
            color: AuraColors.surface.withValues(alpha: 0.78),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AuraColors.line),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Icon(Icons.travel_explore_rounded, color: hue, size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Resultados en YouTube',
                      style: const TextStyle(color: AuraColors.text, fontSize: 16, fontWeight: FontWeight.w800),
                    ),
                  ),
                  if (app.ytSearching)
                    const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                  else
                    Text('${results.length}', style: const TextStyle(color: AuraColors.muted2, fontSize: 12, fontWeight: FontWeight.w700)),
                ],
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: <Widget>[
                  SizedBox(
                    width: 22,
                    height: 22,
                    child: Checkbox(
                      tristate: true,
                      value: selected.isEmpty ? false : allSelected ? true : null,
                      onChanged: results.isEmpty ? null : (_) => _toggleAll(results),
                      side: const BorderSide(color: AuraColors.line),
                      checkColor: AuraColors.surface,
                      activeColor: hue,
                    ),
                  ),
                  TextButton(
                    onPressed: results.isEmpty ? null : () => _toggleAll(results),
                    child: Text(allSelected ? 'Deseleccionar todo' : 'Seleccionar todo'),
                  ),
                  if (selected.isNotEmpty)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(color: hue.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(999)),
                      child: Text('${selected.length} seleccionados', style: TextStyle(color: hue, fontSize: 11, fontWeight: FontWeight.w700)),
                    ),
                  FilledButton.icon(
                    onPressed: selected.isEmpty
                        ? null
                        : () {
                            widget.onDownload(selected);
                            setState(_selectedIds.clear);
                          },
                    icon: const Icon(Icons.download_rounded, size: 18),
                    label: Text(narrow ? 'Descargar (${selected.length})' : 'Descargar seleccionados'),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        if (app.ytError != null)
          _StateCard(icon: Icons.error_outline_rounded, color: AuraColors.rose, message: app.ytError!)
        else if (app.ytSearching && results.isEmpty)
          _StateCard(icon: Icons.hourglass_top_rounded, color: AuraColors.amber, message: 'Buscando en YouTube...')
        else if (results.isEmpty)
          _StateCard(icon: Icons.search_off_rounded, color: AuraColors.muted2, message: 'Sin resultados de YouTube para "$q".')
        else
          Expanded(
            child: ListView.separated(
              padding: const EdgeInsets.only(bottom: 8),
              itemCount: results.length,
              separatorBuilder: (_, _) => const Divider(height: 1, color: AuraColors.line),
              itemBuilder: (BuildContext context, int i) {
                final YoutubeAudioResult r = results[i];
                final bool checked = _selectedIds.contains(r.id);
                return InkWell(
                  onTap: () => _toggle(r),
                  borderRadius: BorderRadius.circular(10),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Checkbox(
                          value: checked,
                          onChanged: (_) => _toggle(r),
                          side: const BorderSide(color: AuraColors.line),
                          checkColor: AuraColors.surface,
                          activeColor: hue,
                        ),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: (Uri.tryParse(r.thumbnailUrl)?.hasAuthority ?? false)
                              ? Image.network(
                                  r.thumbnailUrl,
                                  width: narrow ? 96 : 120,
                                  height: narrow ? 54 : 68,
                                  fit: BoxFit.cover,
                                  errorBuilder: (context, error, stackTrace) => _thumbFallback(narrow),
                                )
                              : _thumbFallback(narrow),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Text(
                                r.title,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(color: AuraColors.text, fontSize: 14, fontWeight: FontWeight.w700, height: 1.25),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                '${r.author} • ${r.durationLabel}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(color: AuraColors.muted, fontSize: 12),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        IconButton.filledTonal(
                          tooltip: 'Descargar',
                          onPressed: () => widget.onDownload(<YoutubeAudioResult>[r]),
                          icon: const Icon(Icons.download_rounded),
                          style: IconButton.styleFrom(
                            backgroundColor: hue.withValues(alpha: 0.14),
                            foregroundColor: hue,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        if (widget.localItems.isNotEmpty) ...<Widget>[
          const SizedBox(height: 6),
          InkWell(
            onTap: () => setState(() => _showLocal = !_showLocal),
            borderRadius: BorderRadius.circular(8),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(children: <Widget>[
                Icon(_showLocal ? Icons.expand_less_rounded : Icons.expand_more_rounded, color: AuraColors.muted),
                const SizedBox(width: 6),
                Text('Coincidencias locales (${widget.localItems.length})', style: const TextStyle(color: AuraColors.muted, fontSize: 12, fontWeight: FontWeight.w700)),
              ]),
            ),
          ),
          if (_showLocal)
            SizedBox(
              height: 180,
              child: ListView(
                children: <Widget>[
                  for (final Track t in widget.localItems) ...<Widget>[
                    Builder(builder: (BuildContext context) {
                      final bool active = app.current?.id == t.id;
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: _LibraryRow(
                          track: t,
                          hue: hue,
                          active: active,
                          playing: active && app.playing,
                          onPlay: () => widget.onPlayLocal(t, widget.localItems),
                          onFav: () => app.toggleFavorite(t.id),
                          onConvert: () => widget.onConvertLocal(t),
                          onDelete: () => app.deleteTrack(t.id),
                        ),
                      );
                    }),
                  ],
                ],
              ),
            ),
        ],
      ],
    );
  }

  Widget _thumbFallback(bool narrow) => Container(
        width: narrow ? 96 : 120,
        height: narrow ? 54 : 68,
        color: AuraColors.surface2,
        child: const Icon(Icons.music_note_rounded, color: AuraColors.muted, size: 20),
      );
}

class _StateCard extends StatelessWidget {
  const _StateCard({required this.icon, required this.color, required this.message});
  final IconData icon;
  final Color color;
  final String message;
  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: AuraColors.surface.withValues(alpha: 0.55), borderRadius: BorderRadius.circular(12), border: Border.all(color: AuraColors.line)),
      child: Row(children: <Widget>[
        Icon(icon, color: color, size: 20),
        const SizedBox(width: 10),
        Expanded(child: Text(message, style: const TextStyle(color: AuraColors.muted, fontSize: 13, height: 1.35))),
      ]),
    );
  }

}

List<YoutubeAudioResult> _filterYoutube(
  List<YoutubeAudioResult> items,
  String q,
  String searchBy,
) {
  final String lq = _normSearch(q);
  if (lq.isEmpty || lq.startsWith('http')) return items;
  bool match(YoutubeAudioResult r) {
    final String t = _normSearch(r.title);
    final String a = _normSearch(r.author);
    if (searchBy == 'Artista') return a.contains(lq);
    if (searchBy == 'Título') return t.contains(lq);
    return t.contains(lq) || a.contains(lq);
  }

  // Prioriza coincidencias; en modo "Solo ..." filtra de verdad.
  final List<YoutubeAudioResult> strict =
      items.where(match).toList(growable: false);
  if (searchBy == 'Artista' || searchBy == 'Título') {
    return strict.isEmpty ? items : strict;
  }
  final List<YoutubeAudioResult> rest =
      items.where((YoutubeAudioResult r) => !match(r)).toList(growable: false);
  return <YoutubeAudioResult>[...strict, ...rest];
}

class _FilterChip extends StatefulWidget {
  const _FilterChip({
    required this.label,
    required this.selected,
    required this.hue,
    required this.onTap,
  });
  final String label;
  final bool selected;
  final Color hue;
  final VoidCallback onTap;
  @override
  State<_FilterChip> createState() => _FilterChipState();
}

class _FilterChipState extends State<_FilterChip> {
  bool _hover = false;
  @override
  Widget build(BuildContext context) {
    final bool on = widget.selected;
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: on
                ? widget.hue.withValues(alpha: 0.16)
                : (_hover
                      ? AuraColors.surface2
                      : AuraColors.surface.withValues(alpha: 0.4)),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: on ? widget.hue.withValues(alpha: 0.45) : AuraColors.line,
            ),
          ),
          child: Text(
            widget.label,
            style: TextStyle(
              color: on ? widget.hue : AuraColors.muted,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
    );
  }
}

class _LibraryRow extends StatefulWidget {
  const _LibraryRow({
    required this.track,
    required this.hue,
    required this.active,
    required this.playing,
    required this.onPlay,
    required this.onFav,
    required this.onConvert,
    required this.onDelete,
  });
  final Track track;
  final Color hue;
  final bool active;
  final bool playing;
  final VoidCallback onPlay;
  final VoidCallback onFav;
  final VoidCallback onConvert;
  final VoidCallback onDelete;
  @override
  State<_LibraryRow> createState() => _LibraryRowState();
}

class _LibraryRowState extends State<_LibraryRow> {
  bool _hover = false;

  /// Si la pista ya está activa y sonando, el botón pausa (no reinicia);
  /// en cualquier otro caso, reproduce desde el principio.
  void _handlePlay() {
    if (widget.active && widget.playing) {
      AppScope.read(context).togglePlay();
    } else {
      widget.onPlay();
    }
  }

  @override
  Widget build(BuildContext context) {
    final Track t = widget.track;
    final Color bg = widget.active
        ? widget.hue.withValues(alpha: 0.10)
        : (_hover
              ? AuraColors.surface2
              : AuraColors.surface.withValues(alpha: 0.35));
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 120),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: widget.active
                ? widget.hue.withValues(alpha: 0.35)
                : AuraColors.line,
          ),
        ),
        child: Row(
          children: <Widget>[
            GestureDetector(
              onTap: _handlePlay,
              child: _CoverArt(track: t, hue: widget.hue, size: 44),
            ),
            const SizedBox(width: 12),
            Expanded(
              flex: 4,
              child: InkWell(
                onTap: _handlePlay,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      t.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: widget.active ? widget.hue : AuraColors.text,
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      t.artist,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AuraColors.muted,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Expanded(
              flex: 3,
              child: Text(
                t.album,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: AuraColors.muted2, fontSize: 11),
              ),
            ),
            SizedBox(
              width: 64,
              child: Text(
                t.format,
                style: const TextStyle(
                  color: AuraColors.muted2,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            SizedBox(
              width: 54,
              child: Text(
                t.duration > Duration.zero ? t.durationLabel : '--:--',
                style: const TextStyle(color: AuraColors.muted2, fontSize: 11),
              ),
            ),
            IconButton(
              onPressed: widget.onFav,
              icon: Icon(
                t.isFavorite
                    ? Icons.favorite_rounded
                    : Icons.favorite_border_rounded,
                size: 18,
              ),
              color: t.isFavorite ? AuraColors.rose : AuraColors.muted2,
              tooltip: 'Favorita',
            ),
            IconButton(
              onPressed: _handlePlay,
              icon: Icon(
                widget.active && widget.playing
                    ? Icons.pause_rounded
                    : Icons.play_arrow_rounded,
                size: 20,
              ),
              tooltip: widget.active && widget.playing
                  ? 'Pausar'
                  : 'Reproducir',
            ),
            PopupMenuButton<String>(
              icon: const Icon(Icons.more_horiz_rounded, color: AuraColors.muted),
              onSelected: (String v) async {
                final a = AppScope.read(context);
                if (v == 'next') await a.playNext(t);
                if (v == 'queue') await a.enqueue(t);
                if (v == 'convert') widget.onConvert();
                if (v == 'delete') widget.onDelete();
                if (v == 'playlist') { if (context.mounted) _addToPlaylistDialog(context, a, t); }
                if (v == 'reveal' && t.localPath != null) { await a.openFolder(p.dirname(t.localPath!)); }
              },
              itemBuilder: (BuildContext context) => const <PopupMenuEntry<String>>[
                PopupMenuItem<String>(value: 'next', child: Text('Reproducir siguiente')),
                PopupMenuItem<String>(value: 'queue', child: Text('Agregar a cola')),
                PopupMenuItem<String>(value: 'convert', child: Text('Convertir formato')),
                PopupMenuItem<String>(value: 'playlist', child: Text('Agregar a lista')),
                PopupMenuItem<String>(value: 'reveal', child: Text('Abrir carpeta')),
                PopupMenuItem<String>(value: 'delete', child: Text('Quitar de biblioteca')),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/* ================= QUEUE ================= */
class _QueuePage extends StatelessWidget {
  const _QueuePage({
    super.key,
    required this.hue,
    required this.app,
    required this.onDownloadUrl,
  });
  final Color hue;
  final AppState app;
  final VoidCallback onDownloadUrl;
  @override
  Widget build(BuildContext context) {
    final List<MediaJob> active = app.jobs
        .where(
          (MediaJob j) =>
              j.state == JobState.running || j.state == JobState.queued,
        )
        .toList();
    final List<MediaJob> done = app.jobs
        .where(
          (MediaJob j) =>
              j.state == JobState.done ||
              j.state == JobState.failed ||
              j.state == JobState.canceled,
        )
        .toList();
    return ListView(
      padding: const EdgeInsets.only(bottom: 8),
      children: <Widget>[
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            const Expanded(
              child: _SectionHead(
                title: 'Cola de descargas y conversiones',
                subtitle: 'Sigue el progreso en tiempo real',
              ),
            ),
            OutlinedButton.icon(
              onPressed: onDownloadUrl,
              icon: const Icon(Icons.link_rounded, size: 16),
              label: const Text('Descargar URL'),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: <Widget>[
            _StatCard(
              label: 'Activas',
              value: '${active.length}',
              hue: AuraColors.amber,
              icon: Icons.downloading_rounded,
            ),
            _StatCard(
              label: 'Completadas',
              value: '${app.jobs.where((j) => j.state == JobState.done).length}',
              hue: AuraColors.green,
              icon: Icons.check_circle_rounded,
            ),
            _StatCard(
              label: 'Con error',
              value: '${app.jobs.where((j) => j.state == JobState.failed).length}',
              hue: AuraColors.rose,
              icon: Icons.error_rounded,
            ),
          ],
        ),
        const SizedBox(height: 14),
        const Text(
          'En curso',
          style: TextStyle(color: AuraColors.text, fontSize: 14, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 10),
        if (active.isEmpty)
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AuraColors.surface.withValues(alpha: 0.4),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AuraColors.line),
            ),
            child: const Text('No hay trabajos activos ahora mismo.', style: TextStyle(color: AuraColors.muted, fontSize: 12)),
          )
        else
          for (final MediaJob j in active)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _JobCard(job: j, onCancel: () => app.cancelJob(j.id), onRetry: () => app.retryJob(j.id)),
            ),
        const SizedBox(height: 14),
        Row(
          children: <Widget>[
            const Expanded(
              child: Text('Historial', style: TextStyle(color: AuraColors.text, fontSize: 14, fontWeight: FontWeight.w700)),
            ),
            if (done.isNotEmpty)
              TextButton(onPressed: () => app.clearFinishedJobs(), child: const Text('Limpiar historial')),
          ],
        ),
        const SizedBox(height: 10),
        if (done.isEmpty)
          const Text('Aun no hay historial.', style: TextStyle(color: AuraColors.muted2, fontSize: 12))
        else
          for (final MediaJob j in done)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _JobCard(job: j, onCancel: () => app.cancelJob(j.id), onRetry: () => app.retryJob(j.id)),
            ),
      ],
    );
  }
}


class _StatCard extends StatelessWidget {
  const _StatCard({required this.label, required this.value, required this.hue, required this.icon});
  final String label;
  final String value;
  final Color hue;
  final IconData icon;
  @override
  Widget build(BuildContext context) {
    return Container(
      width: 180,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AuraColors.surface.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AuraColors.line),
      ),
      child: Row(children: <Widget>[
        Container(
          width: 36, height: 36,
          decoration: BoxDecoration(color: hue.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(10)),
          child: Icon(icon, color: hue, size: 18),
        ),
        const SizedBox(width: 10),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
          Text(value, style: const TextStyle(color: AuraColors.text, fontSize: 18, fontWeight: FontWeight.w800)),
          Text(label, style: const TextStyle(color: AuraColors.muted2, fontSize: 11)),
        ])),
      ]),
    );
  }
}
class _JobCard extends StatelessWidget {
  const _JobCard({
    required this.job,
    required this.onCancel,
    required this.onRetry,
  });
  final MediaJob job;
  final VoidCallback onCancel;
  final VoidCallback onRetry;
  @override
  Widget build(BuildContext context) {
    final Color c = _jobColor(job.state);
    final bool active =
        job.state == JobState.running || job.state == JobState.queued;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AuraColors.surface.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AuraColors.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: c.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  job.type == JobType.download
                      ? Icons.download_rounded
                      : Icons.sync_alt_rounded,
                  color: c,
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      job.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AuraColors.text,
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      job.subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AuraColors.muted2,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
              if (active)
                IconButton(
                  onPressed: onCancel,
                  icon: const Icon(Icons.close_rounded, size: 18),
                  tooltip: 'Cancelar',
                ),
              if (job.state == JobState.failed)
                IconButton(
                  onPressed: onRetry,
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                  tooltip: 'Reintentar',
                ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              _Pill(label: job.typeLabel, hue: c),
              Text(
                job.stateLabel,
                style: TextStyle(
                  color: c,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          LinearProgressIndicator(
            value: job.state == JobState.running
                ? (job.progress > 0 ? job.progress : null)
                : job.progress,
            minHeight: 4,
            backgroundColor: AuraColors.surface3,
            color: c,
            borderRadius: BorderRadius.circular(99),
          ),
          if (job.error != null && job.error!.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                job.error!,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: AuraColors.rose, fontSize: 10),
              ),
            ),
        ],
      ),
    );
  }
}

/* ================= SETTINGS ================= */
class _SettingsPage extends StatelessWidget {
  const _SettingsPage({super.key, required this.hue, required this.app});
  final Color hue;
  final AppState app;
  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.only(bottom: 8),
      children: <Widget>[
        const _SectionHead(
          title: 'Ajustes',
          subtitle: 'Configura AuraMedia a tu manera',
        ),
        const SizedBox(height: 14),
        _SettingBlock(
          title: 'Apariencia',
          children: <Widget>[
            _SettingRow(
              icon: Icons.palette_rounded,
              hue: AuraColors.teal,
              title: 'Piel (skin)',
              subtitle:
                  'Paleta glassmorphism activa: ${skinPalettes.firstWhere((SkinPalette p) => p.id == app.skin, orElse: () => skinPalettes.first).name}',
            ),
            _SkinGrid(app: app),
          ],
        ),
        const SizedBox(height: 12),
        _SyncSettingsBlock(app: app),
        const SizedBox(height: 12),
        _SettingBlock(
          title: 'Biblioteca y descargas',
          children: <Widget>[
            _SettingRow(
              icon: Icons.folder_rounded,
              hue: hue,
              title: 'Carpeta de descargas',
              subtitle: app.downloadDir.isEmpty
                  ? 'Sin configurar'
                  : app.canPickDownloadDir
                  ? app.downloadDir
                  : '${app.downloadDir}\nCarpeta privada de la app; las descargas se añaden a tu biblioteca.',
              action: app.canPickDownloadDir
                  ? Wrap(spacing: 4, runSpacing: 4, children: <Widget>[
                      TextButton(onPressed: () => app.pickDownloadDir(), child: const Text('Cambiar')),
                      TextButton(onPressed: app.downloadDir.isEmpty ? null : () => app.openFolder(app.downloadDir), child: const Text('Abrir')),
                    ])
                  : null,
            ),
            _SettingRow(
              icon: Icons.playlist_play_rounded,
              hue: AuraColors.amber,
              title: 'Playlists M3U',
              subtitle: 'Importa o exporta rutas locales (M3U/M3U8)',
              action: Wrap(spacing: 4, runSpacing: 4, children: <Widget>[
                TextButton(onPressed: () async { final n = await app.importM3U(); if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(n>0 ? n == 1 ? 'Importada 1 pista desde M3U.' : 'Importadas $n pistas desde M3U.' : 'No se importaron pistas.'))); }, child: const Text('Importar')),
                TextButton(onPressed: () async { final pth = await app.exportM3U(); if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(pth==null ? 'No se pudo exportar.' : 'Exportado: $pth'))); }, child: const Text('Exportar')),
              ]),
            ),
            _SettingRow(
              icon: Icons.library_music_rounded,
              hue: AuraColors.indigo,
              title: 'Importar archivos de audio',
              subtitle: 'Agrega pistas a tu biblioteca local',
              action: TextButton(
                onPressed: () => app.importFiles(),
                child: const Text('Importar'),
              ),
            ),
            _SettingRow(
              icon: Icons.create_new_folder_rounded,
              hue: AuraColors.green,
              title: 'Escanear carpeta',
              subtitle: 'Indexa todos los audios de una carpeta',
              action: TextButton(
                onPressed: () => app.scanFolder(),
                child: const Text('Escanear'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        _SettingBlock(
          title: 'Conversión',
          children: <Widget>[
            _SettingRow(
              icon: Icons.sync_alt_rounded,
              hue: AuraColors.amber,
              title: 'Formato por defecto',
              subtitle: 'Se usará al convertir rápido',
              action: DropdownButton<String>(
                value: app.defaultConvertFormat,
                dropdownColor: AuraColors.surface2,
                underline: const SizedBox.shrink(),
                items: const <DropdownMenuItem<String>>[
                  DropdownMenuItem(value: 'mp3', child: Text('MP3')),
                  DropdownMenuItem(value: 'm4a', child: Text('M4A')),
                  DropdownMenuItem(value: 'wav', child: Text('WAV')),
                  DropdownMenuItem(value: 'flac', child: Text('FLAC')),
                  DropdownMenuItem(value: 'aac', child: Text('AAC')),
                  DropdownMenuItem(value: 'ogg', child: Text('OGG')),
                ],
                onChanged: (String? v) {
                  if (v != null) app.setDefaultConvertFormat(v);
                },
              ),
            ),
            _SettingRow(
              icon: Icons.info_outline_rounded,
              hue: AuraColors.muted,
              title: 'Conversión',
              subtitle: Platform.isAndroid
                  ? 'La app incluye FFmpeg: no necesitas instalar nada más.'
                  : 'La conversión usa FFmpeg. Instálalo y asegúrate de que "ffmpeg" esté disponible en el sistema.',
            ),
          ],
        ),
        const SizedBox(height: 12),
        _SettingBlock(
          title: 'Privacidad y uso',
          children: <Widget>[
            _SettingRow(
              icon: Icons.lock_rounded,
              hue: AuraColors.teal,
              title: 'Privado por defecto',
              subtitle: 'AuraMedia no incluye perfiles públicos ni funciones sociales.',
            ),
            _SettingRow(
              icon: Icons.verified_user_rounded,
              hue: AuraColors.green,
              title: 'Uso permitido',
              subtitle: 'Descarga/convierte solo contenido propio o con permiso. Respeta los términos de la fuente.',
            ),
          ],
        ),
        const SizedBox(height: 12),
        _SettingBlock(
          title: 'Reproducción y extras',
          children: <Widget>[
            _SettingRow(
              icon: Icons.speed_rounded,
              hue: AuraColors.indigo,
              title: 'Velocidad',
              subtitle: 'Actual: ${_speedLabel(app.playbackRate)}x',
              action: Wrap(spacing: 4, children: <Widget>[
                for (final double r in const <double>[0.75, 1.0, 1.25, 1.5, 2.0])
                  ChoiceChip(label: Text('${_speedLabel(r)}x'), selected: (app.playbackRate - r).abs() < 0.01, onSelected: (_) => app.setPlaybackRate(r)),
              ]),
            ),
            _SettingRow(
              icon: Icons.swap_horiz_rounded,
              hue: AuraColors.indigo,
              title: 'Fundido entre canciones',
              subtitle: app.crossfadeEnabled
                  ? '${app.crossfadeSeconds} s entre pistas'
                  : 'Desactivado',
              action: Wrap(spacing: 4, children: <Widget>[
                FilterChip(
                  label: const Text('Activado'),
                  selected: app.crossfadeEnabled,
                  onSelected: (_) =>
                      app.setCrossfadeEnabled(!app.crossfadeEnabled),
                ),
                if (app.crossfadeEnabled)
                  for (final int s in const <int>[2, 3, 5, 8])
                    ChoiceChip(
                      label: Text('${s}s'),
                      selected: app.crossfadeSeconds == s,
                      onSelected: (_) => app.setCrossfadeSeconds(s),
                    ),
              ]),
            ),
            _SettingRow(
              icon: Icons.bedtime_rounded,
              hue: AuraColors.amber,
              title: 'Temporizador de sueño',
              subtitle: app.sleepRemaining == null ? 'Desactivado' : 'Quedan ${_fmt(app.sleepRemaining!)}',
              action: Wrap(spacing: 4, children: <Widget>[
                TextButton(onPressed: () => app.setSleepTimerMinutes(15), child: const Text('15m')),
                TextButton(onPressed: () => app.setSleepTimerMinutes(30), child: const Text('30m')),
                TextButton(onPressed: () => app.setSleepTimerMinutes(60), child: const Text('60m')),
                TextButton(onPressed: () => app.setSleepTimerMinutes(null), child: const Text('Off')),
              ]),
            ),
            _SettingRow(
              icon: Icons.auto_awesome_rounded,
              hue: AuraColors.teal,
              title: 'Tu DJ local',
              subtitle: 'Modo: ${_djLabel(app.djMode)} (usa tu biblioteca local)',
              action: Wrap(spacing: 4, children: <Widget>[
                for (final String m in const <String>['off', 'chill', 'energia', 'enfoque', 'noche'])
                  ChoiceChip(label: Text(_djLabel(m)), selected: app.djMode == m, onSelected: (_) => app.setDjMode(m)),
                TextButton(onPressed: app.playDj, child: const Text('Play')),
              ]),
            ),
            _SettingRow(
              icon: Icons.folder_special_rounded,
              hue: AuraColors.green,
              title: 'Auto-scan carpetas',
              subtitle: app.watchFolders.isEmpty ? 'Sin carpetas vigiladas' : app.watchFolders.join(' • '),
              action: Wrap(spacing: 4, children: <Widget>[
                TextButton(onPressed: app.addWatchFolder, child: const Text('Agregar')),
                TextButton(onPressed: app.scanWatchFolders, child: const Text('Escanear')),
              ]),
            ),
            _SettingRow(
              icon: Icons.palette_rounded,
              hue: AuraColors.rose,
              title: 'Efectos visuales',
              subtitle: app.auroraEnabled || app.beatBuddyEnabled
                  ? 'Aurora: luces de fondo · BeatBuddy: ecualizador en la barra'
                  : 'Desactivados: activa Aurora o BeatBuddy para verlos',
              action: Wrap(spacing: 8, children: <Widget>[
                FilterChip(label: const Text('Aurora'), selected: app.auroraEnabled, onSelected: (_) => app.toggleAurora()),
                FilterChip(label: const Text('BeatBuddy'), selected: app.beatBuddyEnabled, onSelected: (_) => app.toggleBeatBuddy()),
              ]),
            ),
          ],
        ),
        const SizedBox(height: 12),
        _SettingBlock(
          title: 'Acerca de',
          children: <Widget>[
            _SettingRow(
              icon: Icons.graphic_eq_rounded,
              hue: AuraColors.indigo,
              title: 'AuraMedia',
              subtitle: 'Reproductor, descarga y conversión de audio personal para Windows y Android. Marca Aura Wave: interfaz glassmorphism oscura premium. Uso privado, sin funciones sociales.',
            ),
            _SettingRow(
              icon: Icons.new_releases_rounded,
              hue: AuraColors.teal,
              title: 'Novedades 0.3.0',
              subtitle: 'Sincronización Wi-Fi PC↔móvil en la misma red, bidireccional y solo tras autorización manual · Biblioteca global o carpeta por dispositivo · Control con auriculares Bluetooth · 6 pieles glassmorphism · Enlaces de YouTube pegables · Aurora y BeatBuddy.',
            ),
            _SettingRow(
              icon: Icons.menu_book_rounded,
              hue: AuraColors.amber,
              title: 'Cómo usar',
              subtitle: 'Importa archivos o escanea una carpeta; reproduce desde Biblioteca (el botón pausa si ya suena). Busca por artista/título o pega un enlace de YouTube. En el menú de cada pista: convertir, añadir a cola o a una lista. Para sincronizar, activa el servidor en Ajustes y autoriza cada dispositivo desde el PC. Descargas solo de contenido propio o con permiso.',
            ),
            _SettingRow(
              icon: Icons.palette_rounded,
              hue: AuraColors.rose,
              title: 'Diseño y desarrollo',
              subtitle: 'Interfaz glassmorphism con pieles de colores, reproductor con letras sincronizadas, cola persistente y pantalla completa "Ahora suena". Creado para uso personal y familiar.',
            ),
            _SettingRow(
              icon: Icons.code_rounded,
              hue: AuraColors.muted,
              title: 'Versión',
              subtitle: '0.3.0',
            ),
          ],
        ),
      ],
    );
  }
}

class _SettingBlock extends StatelessWidget {
  const _SettingBlock({required this.title, required this.children});
  final String title;
  final List<Widget> children;
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AuraColors.surface.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(AuraRadii.lg),
        border: Border.all(color: AuraColors.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            title,
            style: const TextStyle(
              color: AuraColors.text,
              fontSize: 13,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 10),
          for (int i = 0; i < children.length; i++) ...<Widget>[
            children[i],
            if (i != children.length - 1) const Divider(height: 16),
          ],
        ],
      ),
    );
  }
}

class _SettingRow extends StatelessWidget {
  const _SettingRow({
    required this.icon,
    required this.hue,
    required this.title,
    required this.subtitle,
    this.action,
  });
  final IconData icon;
  final Color hue;
  final String title;
  final String subtitle;
  final Widget? action;
  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints c) {
        final bool narrow = c.maxWidth < 520;
        final Widget leading = Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: hue.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, color: hue, size: 20),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    title,
                    style: const TextStyle(
                      color: AuraColors.text,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: const TextStyle(
                      color: AuraColors.muted2,
                      fontSize: 11,
                      height: 1.4,
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
        if (action == null) return leading;
        if (narrow) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[leading, const SizedBox(height: 8), action!],
          );
        }
        return Row(
          children: <Widget>[
            Expanded(child: leading),
            const SizedBox(width: 8),
            Flexible(child: action!),
          ],
        );
      },
    );
  }
}

/* ================= SINCRONIZACIÓN WI-FI ================= */
class _SyncSettingsBlock extends StatefulWidget {
  const _SyncSettingsBlock({required this.app});
  final AppState app;
  @override
  State<_SyncSettingsBlock> createState() => _SyncSettingsBlockState();
}

class _SyncSettingsBlockState extends State<_SyncSettingsBlock> {
  Timer? _pairPoll;
  late final TextEditingController _host =
      TextEditingController(text: widget.app.syncHost);
  late final TextEditingController _code = TextEditingController();
  late final TextEditingController _name =
      TextEditingController(text: widget.app.syncDeviceName);

  Future<void> _act(Future<void> Function() fn) async {
    await fn();
    if (mounted) setState(() {});
  }

  /// Prepares and runs the sync in one tap. Only conflicts need confirmation.
  Future<void> _syncNow() async {
    final SyncPlan? plan = await widget.app.prepareSyncPlan();
    if (!mounted || plan == null) return;
    if (plan.conflicts.isNotEmpty) {
      final bool? ok = await showDialog<bool>(
        context: context,
        builder: (BuildContext ctx) => AlertDialog(
          backgroundColor: AuraColors.surface2,
          title: Text(
            'Sincronizar ahora',
            style: TextStyle(color: AuraColors.text, fontSize: 16),
          ),
          content: Text(
            'Se enviarán ${plan.toPush.length} archivos y se recibirán ${plan.toPull.length} '
            '(${_fmtBytes(plan.totalBytes)}). '
            '${plan.conflicts.length} conflictos de nombre se omitirán. '
            'Solo continúa si son tus dispositivos y tu contenido.',
            style: TextStyle(color: AuraColors.muted, fontSize: 13),
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Sincronizar'),
            ),
          ],
        ),
      );
      if (ok != true) return;
    }
    await widget.app.syncNow(plan: plan);
    if (mounted) setState(() {});
  }

  /// Fills address and code from a scanned QR, then pairs automatically.
  Future<void> _scanPairQr() async {
    final List<String>? pair = await Navigator.of(context).push<List<String>>(
      MaterialPageRoute<List<String>>(
        builder: (BuildContext context) => const _SyncQrScanScreen(),
      ),
    );
    if (!mounted || pair == null || pair.length != 2) return;
    _host.text = pair.first;
    _code.text = pair.last;
    widget.app.syncHost = pair.first;
    setState(() {});
    await _act(() => widget.app.pairSyncHost(pair.first, pair.last));
    _startPairPolling();
  }

  /// Watches for the PC authorization so the user need not press "Comprobar".
  void _startPairPolling() {
    _pairPoll?.cancel();
    int checks = 0;
    _pairPoll = Timer.periodic(const Duration(seconds: 2), (Timer timer) async {
      if (!mounted || checks++ >= 30) {
        timer.cancel();
        return;
      }
      final String message = widget.app.syncMessage;
      if (message.contains('Autorizado') || message.contains('rechaz')) {
        timer.cancel();
        return;
      }
      if (widget.app.syncBusy) return;
      await widget.app.checkSyncPair(_code.text);
    });
  }

  String _fmtBytes(int bytes) {
    if (bytes < 1024 * 1024) return '${(bytes / 1024).round()} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  @override
  void dispose() {
    _pairPoll?.cancel();
    _host.dispose();
    _code.dispose();
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final AppState app = widget.app;
    return _SettingBlock(
      title: 'Sincronización Wi-Fi',
      children: <Widget>[
        _SettingRow(
          icon: Icons.router_rounded,
          hue: AuraColors.indigo,
          title: app.syncServerRunning ? 'Servidor activo' : 'Servidor del PC',
          subtitle: app.syncServerRunning
              ? 'Dirección: ${app.syncAddress}\nCódigo: ${app.syncCode}\nComparte el código solo con tus dispositivos.'
              : 'Actívalo en el PC. El móvil se conecta por la misma Wi-Fi; nadie podrá sincronizar sin tu autorización.',
          action: Wrap(
            spacing: 6,
            children: <Widget>[
              TextButton(
                onPressed: () => _act(
                  app.syncServerRunning ? app.stopSyncServer : app.startSyncServer,
                ),
                child: Text(app.syncServerRunning ? 'Detener' : 'Activar'),
              ),
            ],
          ),
        ),
        if (app.syncServerRunning && app.syncCode.isNotEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(
              children: <Widget>[
                Container(
                  padding: const EdgeInsets.all(8),
                  color: Colors.white,
                  child: QrImageView(
                    data: buildSyncPairQr(app.syncAddress, app.syncCode),
                    version: QrVersions.auto,
                    size: 132,
                    backgroundColor: Colors.white,
                  ),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Text(
                    'Escanea este QR con el móvil para rellenar la dirección y el código.',
                    style: TextStyle(color: AuraColors.muted, fontSize: 12),
                  ),
                ),
              ],
            ),
          ),
        if (app.syncPending.isNotEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  'Solicitudes pendientes',
                  style: TextStyle(
                    color: AuraColors.amber,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                for (final MapEntry<String, String> e
                    in app.syncPending.entries)
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: Text(
                          '${e.value} (${e.key.substring(0, e.key.length.clamp(0, 8))})',
                          style: TextStyle(color: AuraColors.muted, fontSize: 11),
                        ),
                      ),
                      TextButton(
                        onPressed: () => _act(() => app.rejectSyncDevice(e.key)),
                        child: const Text('Rechazar'),
                      ),
                      TextButton(
                        onPressed: () => _act(() => app.approveSyncDevice(e.key)),
                        child: const Text('Autorizar'),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        if (app.syncTrusted.isNotEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  'Dispositivos autorizados',
                  style: TextStyle(
                    color: AuraColors.green,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                for (final SyncTrustedDevice d in app.syncTrusted)
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: Text(
                          d.name,
                          style: TextStyle(color: AuraColors.muted, fontSize: 11),
                        ),
                      ),
                      TextButton(
                        onPressed: () => _act(() => app.revokeSyncDevice(d.id)),
                        child: const Text('Quitar'),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        if (app.syncToken.isNotEmpty && app.syncHost.isNotEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(
              children: <Widget>[
                const Expanded(
                  child: Text(
                    'Conexión guardada',
                    style: TextStyle(color: AuraColors.muted, fontSize: 12),
                  ),
                ),
                TextButton(
                  onPressed: app.syncBusy ? null : () => _act(app.reconnectSyncHost),
                  child: const Text('Conectar'),
                ),
              ],
            ),
          ),
        _SettingRow(
          icon: Icons.smartphone_rounded,
          hue: AuraColors.teal,
          title: 'Conectar este dispositivo',
          subtitle: 'IP del PC y código mostrados en el servidor.',
          action: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              TextField(
                controller: _host,
                keyboardType: TextInputType.url,
                decoration: const InputDecoration(
                  labelText: 'IP: Puerto',
                  isDense: true,
                ),
                onChanged: (String v) => app.syncHost = v.trim(),
              ),
              const SizedBox(height: 6),
              TextField(
                controller: _code,
                keyboardType: TextInputType.number,
                maxLength: 6,
                decoration: const InputDecoration(
                  labelText: 'Código de 6 dígitos',
                  isDense: true,
                  counterText: '',
                ),
              ),
              const SizedBox(height: 4),
              Wrap(
                spacing: 6,
                children: <Widget>[
                  if (Platform.isAndroid || Platform.isIOS)
                    TextButton(
                      onPressed: app.syncBusy ? null : _scanPairQr,
                      child: const Text('Escanear QR'),
                    ),
                  TextButton(
                    onPressed: app.syncBusy
                        ? null
                        : () => _act(
                            () => app.pairSyncHost(
                              _host.text,
                              _code.text,
                            ),
                          ),
                    child: const Text('Emparejar'),
                  ),
                  TextButton(
                    onPressed: app.syncBusy
                        ? null
                        : () => _act(() => app.checkSyncPair(_code.text)),
                    child: const Text('Comprobar'),
                  ),
                ],
              ),
            ],
          ),
        ),
        _SettingRow(
          icon: Icons.badge_rounded,
          hue: AuraColors.rose,
          title: 'Nombre de este dispositivo',
          subtitle: 'Así aparecerá en la lista del PC.',
          action: TextField(
            controller: _name,
            decoration: const InputDecoration(labelText: 'Nombre', isDense: true),
            onChanged: (String v) => app.syncDeviceName = v.trim(),
          ),
        ),
        _SettingRow(
          icon: Icons.folder_copy_rounded,
          hue: AuraColors.amber,
          title: 'Qué sincronizar',
          subtitle: app.syncScope == SyncScope.global
              ? 'Biblioteca global: todas las descargas del PC (excepto la carpeta Sync).'
              : 'Biblioteca individual: solo tu carpeta por dispositivo (Sync/<dispositivo>).',
          action: Wrap(
            spacing: 6,
            children: <Widget>[
              ChoiceChip(
                label: const Text('Global'),
                selected: app.syncScope == SyncScope.global,
                onSelected: (_) => _act(
                  () => app.setSyncScope(SyncScope.global),
                ),
              ),
              ChoiceChip(
                label: const Text('Por dispositivo'),
                selected: app.syncScope == SyncScope.device,
                onSelected: (_) => _act(
                  () => app.setSyncScope(SyncScope.device),
                ),
              ),
            ],
          ),
        ),
        if (app.syncMessage.isNotEmpty || app.error != null)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              app.error ?? app.syncMessage,
              style: TextStyle(
                color: app.error != null ? AuraColors.rose : AuraColors.muted2,
                fontSize: 11,
              ),
            ),
          ),
        if (app.syncBusy && app.syncProgress.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              app.syncProgress,
              style: TextStyle(color: AuraColors.teal, fontSize: 11),
            ),
          ),
        Align(
          alignment: Alignment.centerRight,
          child: FilledButton.icon(
            onPressed: app.syncBusy ? null : _syncNow,
            icon: const Icon(Icons.sync_rounded, size: 16),
            label: const Text('Sincronizar ahora'),
          ),
        ),
      ],
    );
  }
}

class _SyncQrScanScreen extends StatefulWidget {
  const _SyncQrScanScreen();

  @override
  State<_SyncQrScanScreen> createState() => _SyncQrScanScreenState();
}

class _SyncQrScanScreenState extends State<_SyncQrScanScreen> {
  late final MobileScannerController _controller = MobileScannerController(
    formats: const <BarcodeFormat>[BarcodeFormat.qrCode],
  );
  bool _done = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onDetect(BarcodeCapture capture) {
    if (_done || capture.barcodes.isEmpty) return;
    final String? raw = capture.barcodes.first.rawValue;
    if (raw == null) return;
    final ({String host, String code})? pair = parseSyncPairQr(raw);
    if (pair == null) return;
    _done = true;
    Navigator.of(context).pop<List<String>>(<String>[pair.host, pair.code]);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0A0D12),
      appBar: AppBar(
        backgroundColor: AuraColors.surface,
        foregroundColor: AuraColors.text,
        title: const Text('Escanear QR de sincronización'),
      ),
      body: Column(
        children: <Widget>[
          const Padding(
            padding: EdgeInsets.all(16),
            child: Text(
              'Apunta la cámara al QR que muestra el PC.',
              style: TextStyle(color: AuraColors.muted, fontSize: 13),
            ),
          ),
          Expanded(
            child: MobileScanner(
              controller: _controller,
              onDetect: _onDetect,
              errorBuilder: (BuildContext context, MobileScannerException error) {
                return Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      'No se pudo abrir la cámara: '
                      '${error.errorDetails?.message ?? 'permiso denegado'}',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: AuraColors.rose, fontSize: 13),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

/* ================= SKINS (PIELES) ================= */
class _SkinGrid extends StatelessWidget {
  const _SkinGrid({required this.app});
  final AppState app;
  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 10,
      runSpacing: 10,
      children: <Widget>[
        for (final SkinPalette p in skinPalettes)
          _SkinCard(
            palette: p,
            selected: app.skin == p.id,
            onTap: () => app.setSkin(p.id),
          ),
      ],
    );
  }
}

class _SkinCard extends StatelessWidget {
  const _SkinCard({
    required this.palette,
    required this.selected,
    required this.onTap,
  });
  final SkinPalette palette;
  final bool selected;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final SkinPalette p = palette;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        width: 162,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: p.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected ? p.primary : AuraColors.line,
            width: selected ? 2 : 1,
          ),
          boxShadow: selected
              ? <BoxShadow>[
                  BoxShadow(
                    color: p.primary.withValues(alpha: 0.25),
                    blurRadius: 12,
                  ),
                ]
              : null,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Row(
              children: <Widget>[
                _swatch(p.primary),
                const SizedBox(width: 5),
                _swatch(p.secondary),
                const SizedBox(width: 5),
                _swatch(p.rose),
                const SizedBox(width: 5),
                _swatch(p.surface3),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: <Widget>[
                Text(
                  p.name,
                  style: TextStyle(
                    color: AuraColors.text,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (selected)
                  Icon(Icons.check_circle_rounded, size: 15, color: p.primary),
              ],
            ),
            const SizedBox(height: 2),
            Text(
              p.tagline,
              style: const TextStyle(color: AuraColors.muted2, fontSize: 10.5),
            ),
          ],
        ),
      ),
    );
  }

  Widget _swatch(Color c) {
    return Container(
      width: 14,
      height: 14,
      decoration: BoxDecoration(
        color: c,
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white.withValues(alpha: 0.15)),
      ),
    );
  }
}

/* ================= NOW PLAYING PANEL + BAR ================= */
class _NowPlayingPanel extends StatelessWidget {
  const _NowPlayingPanel({
    required this.app,
    required this.hue,
    required this.onExpand,
    required this.onConvert,
  });
  final AppState app;
  final Color hue;
  final VoidCallback onExpand;
  final VoidCallback onConvert;
  @override
  Widget build(BuildContext context) {
    final Track? t = app.current;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AuraColors.surface.withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(AuraRadii.xl),
        border: Border.all(color: AuraColors.line),
      ),
      child: t == null ? _noTrack() : _content(context, t),
    );
  }

  Widget _noTrack() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        const Text(
          'Ahora suena',
          style: TextStyle(
            color: AuraColors.text,
            fontSize: 14,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 16),
        Expanded(
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Icon(
                  Icons.music_off_rounded,
                  color: AuraColors.muted2.withValues(alpha: 0.6),
                  size: 42,
                ),
                const SizedBox(height: 10),
                const Text(
                  'Nada reproduciendose',
                  style: TextStyle(color: AuraColors.muted, fontSize: 13),
                ),
                const SizedBox(height: 4),
                const Text(
                  'Elige una pista de tu biblioteca',
                  style: TextStyle(color: AuraColors.muted2, fontSize: 11),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _content(BuildContext context, Track t) {
    final double prog = (app.duration.inMilliseconds <= 0)
        ? 0.0
        : (app.position.inMilliseconds / app.duration.inMilliseconds).clamp(
            0.0,
            1.0,
          );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Row(
          children: <Widget>[
            const Expanded(
              child: Text(
                'Ahora suena',
                style: TextStyle(
                  color: AuraColors.text,
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            IconButton(
              onPressed: onConvert,
              icon: const Icon(Icons.sync_alt_rounded, size: 18),
              tooltip: 'Convertir formato',
            ),
          ],
        ),
        const SizedBox(height: 10),
        Expanded(
          child: Container(
            width: double.infinity,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              gradient: LinearGradient(
                colors: <Color>[
                  hue.withValues(alpha: 0.45),
                  AuraColors.surface2,
                ],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              border: Border.all(color: AuraColors.line),
            ),
            clipBehavior: Clip.antiAlias,
            child: () {
              final String? art = t.artworkPath;
              final bool hasArt = art != null && art.isNotEmpty && File(art).existsSync();
              if (hasArt) {
                return Stack(
                  fit: StackFit.expand,
                  children: <Widget>[
                    Image.file(
                      File(art),
                      fit: BoxFit.cover,
                      errorBuilder: (context, error, stackTrace) => const SizedBox.shrink(),
                    ),
                    Container(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: <Color>[Colors.black.withValues(alpha: 0.05), Colors.black.withValues(alpha: 0.35)],
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                        ),
                      ),
                    ),
                  ],
                );
              }
              return Stack(
                children: <Widget>[
                  Positioned(
                    right: -20,
                    top: -20,
                    child: Container(
                      width: 140,
                      height: 140,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: hue.withValues(alpha: 0.18),
                      ),
                    ),
                  ),
                  Center(
                    child: Icon(
                      t.kind == MediaKind.podcast
                          ? Icons.mic_rounded
                          : (t.kind == MediaKind.recording
                                ? Icons.graphic_eq_rounded
                                : Icons.music_note_rounded),
                      color: Colors.white.withValues(alpha: 0.9),
                      size: 54,
                    ),
                  ),
                ],
              );
            }(),
          ),
        ),
        const SizedBox(height: 14),
        Text(
          t.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            color: AuraColors.text,
            fontSize: 18,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.3,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          '${t.artist} · ${t.album}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(color: AuraColors.muted, fontSize: 12),
        ),
        const SizedBox(height: 12),
        SliderTheme(
          data: SliderTheme.of(context).copyWith(
            trackHeight: 3,
            thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 5),
          ),
          child: Slider(
            value: prog.isNaN ? 0.0 : prog,
            onChanged: (double v) => app.seekFraction(v),
          ),
        ),
        Row(
          children: <Widget>[
            Text(
              _fmt(app.position),
              style: const TextStyle(color: AuraColors.muted2, fontSize: 10),
            ),
            const Spacer(),
            Text(
              _fmt(app.duration),
              style: const TextStyle(color: AuraColors.muted2, fontSize: 10),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            IconButton(
              onPressed: () => app.toggleFavorite(t.id),
              icon: Icon(
                t.isFavorite
                    ? Icons.favorite_rounded
                    : Icons.favorite_border_rounded,
              ),
              color: t.isFavorite ? AuraColors.rose : AuraColors.muted,
            ),
            IconButton(
              onPressed: app.prev,
              icon: const Icon(Icons.skip_previous_rounded),
            ),
            const SizedBox(width: 4),
            _PlayButton(playing: app.playing, onTap: app.togglePlay, hue: hue),
            const SizedBox(width: 4),
            IconButton(
              onPressed: app.next,
              icon: const Icon(Icons.skip_next_rounded),
            ),
            IconButton(
              onPressed: onExpand,
              icon: const Icon(Icons.lyrics_rounded),
              tooltip: 'Letras en pantalla completa',
            ),
          ],
        ),
      ],
    );
  }
}

class _PlayButton extends StatefulWidget {
  const _PlayButton({
    required this.playing,
    required this.onTap,
    required this.hue,
    this.size = 46,
  });
  final bool playing;
  final VoidCallback onTap;
  final Color hue;
  final double size;
  @override
  State<_PlayButton> createState() => _PlayButtonState();
}

class _PlayButtonState extends State<_PlayButton> {
  bool _hover = false;
  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          width: widget.size,
          height: widget.size,
          decoration: BoxDecoration(
            color: _hover ? AuraColors.text : widget.hue,
            shape: BoxShape.circle,
            boxShadow: <BoxShadow>[
              BoxShadow(
                color: widget.hue.withValues(alpha: _hover ? 0.35 : 0.18),
                blurRadius: 16,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Icon(
            widget.playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
            color: const Color(0xFF0A1014),
            size: widget.size * 0.52,
          ),
        ),
      ),
    );
  }
}

/// Mini ecualizador animado que aparece en la barra inferior cuando
/// BeatBuddy está activo y hay algo reproduciéndose.
class _BeatBuddyBars extends StatefulWidget {
  const _BeatBuddyBars({required this.hue});
  final Color hue;
  @override
  State<_BeatBuddyBars> createState() => _BeatBuddyBarsState();
}

class _BeatBuddyBarsState extends State<_BeatBuddyBars>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 720),
  )..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 26,
      height: 22,
      child: AnimatedBuilder(
        animation: _c,
        builder: (BuildContext context, _) => Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: <Widget>[
            for (int i = 0; i < 4; i++)
              Builder(
                builder: (BuildContext context) {
                  final double phase = (_c.value + i * 0.25) % 1.0;
                  final double tri = phase < 0.5 ? phase * 2 : (1 - phase) * 2;
                  return Container(
                    width: 4,
                    height: 5 + 16 * tri,
                    decoration: BoxDecoration(
                      color: widget.hue,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  );
                },
              ),
          ],
        ),
      ),
    );
  }
}

class _PlayerBar extends StatelessWidget {
  const _PlayerBar({required this.app, required this.hue, required this.onExpand});
  final AppState app;
  final Color hue;
  final VoidCallback onExpand;
  @override
  Widget build(BuildContext context) {
    final Track? t = app.current;
    final double prog = (app.duration.inMilliseconds <= 0)
        ? 0.0
        : (app.position.inMilliseconds / app.duration.inMilliseconds).clamp(0.0, 1.0);
    if (app.miniPlayerMode) {
      return Container(
        padding: const EdgeInsets.fromLTRB(12, 6, 12, 6),
        decoration: BoxDecoration(
          color: const Color(0xFF0D121A).withValues(alpha: 0.96),
          border: const Border(top: BorderSide(color: AuraColors.line)),
        ),
        child: Row(children: <Widget>[
          InkWell(
            onTap: t == null ? null : onExpand,
            child: _CoverArt(
              track: t ?? const Track(id: 'none', title: 'Nada', artist: '-', album: '-', duration: Duration.zero, format: '---', kind: MediaKind.music),
              hue: hue,
              size: 34,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(child: InkWell(
            onTap: t == null ? null : onExpand,
            child: Text(t?.title ?? 'Nada en reproducción', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: AuraColors.text, fontSize: 12, fontWeight: FontWeight.w700)),
          )),
          IconButton(onPressed: t == null ? null : app.prev, icon: const Icon(Icons.skip_previous_rounded), visualDensity: VisualDensity.compact, iconSize: 20),
          _PlayButton(playing: app.playing, onTap: app.togglePlay, hue: hue, size: 34),
          IconButton(onPressed: t == null ? null : app.next, icon: const Icon(Icons.skip_next_rounded), visualDensity: VisualDensity.compact, iconSize: 20),
          IconButton(onPressed: t == null ? null : app.toggleMute, icon: Icon(app.muted ? Icons.volume_off_rounded : Icons.volume_up_rounded, size: 18), tooltip: app.muted ? 'Activar sonido' : 'Silenciar'),
          IconButton(onPressed: app.toggleMiniPlayer, icon: const Icon(Icons.unfold_more_rounded, size: 18), tooltip: 'Modo normal'),
        ]),
      );
    }
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
      decoration: BoxDecoration(
        color: const Color(0xFF0D121A).withValues(alpha: 0.96),
        border: const Border(top: BorderSide(color: AuraColors.line)),
      ),
      child: LayoutBuilder(
        builder: (BuildContext context, BoxConstraints c) {
          final bool wide = c.maxWidth >= 860;
          final Widget trackInfo = InkWell(
            onTap: t == null ? null : onExpand,
            child: Row(children: <Widget>[
              _CoverArt(
                track: t ?? const Track(id: 'none', title: 'Nada', artist: '-', album: '-', duration: Duration.zero, format: '---', kind: MediaKind.music),
                hue: hue,
                size: 42,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: <Widget>[
                  Text(t?.title ?? 'Nada en reproducción', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: AuraColors.text, fontSize: 13, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 2),
                  Text(t == null ? 'Importa o elige una pista para empezar' : '${t.artist} • ${t.album}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: AuraColors.muted2, fontSize: 11)),
                ]),
              ),
            ]),
          );

          final Widget controls = Column(mainAxisSize: MainAxisSize.min, children: <Widget>[
            Row(mainAxisAlignment: MainAxisAlignment.center, mainAxisSize: MainAxisSize.min, children: <Widget>[
              IconButton(onPressed: t == null ? null : app.prev, icon: const Icon(Icons.skip_previous_rounded), visualDensity: VisualDensity.compact),
              const SizedBox(width: 4),
              _PlayButton(playing: app.playing, onTap: app.togglePlay, hue: hue, size: wide ? 42 : 40),
              const SizedBox(width: 4),
              IconButton(onPressed: t == null ? null : app.next, icon: const Icon(Icons.skip_next_rounded), visualDensity: VisualDensity.compact),
            ]),
            const SizedBox(height: 2),
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: wide ? 520 : 420),
              child: Row(children: <Widget>[
                SizedBox(width: 40, child: Text(_fmt(app.position), textAlign: TextAlign.right, style: const TextStyle(color: AuraColors.muted2, fontSize: 10))),
                Expanded(child: Slider(value: prog.isNaN ? 0.0 : prog, onChanged: t == null ? null : (double v) => app.seekFraction(v))),
                SizedBox(width: 40, child: Text(_fmt(app.duration), style: const TextStyle(color: AuraColors.muted2, fontSize: 10))),
              ]),
            ),
          ]);

          if (!wide) {
            return Column(mainAxisSize: MainAxisSize.min, children: <Widget>[
              Row(children: <Widget>[
                Expanded(child: trackInfo),
                const SizedBox(width: 8),
                IconButton(onPressed: t == null ? null : app.prev, icon: const Icon(Icons.skip_previous_rounded), visualDensity: VisualDensity.compact),
                _PlayButton(playing: app.playing, onTap: app.togglePlay, hue: hue, size: 40),
                IconButton(onPressed: t == null ? null : app.next, icon: const Icon(Icons.skip_next_rounded), visualDensity: VisualDensity.compact),
              ]),
              Row(children: <Widget>[
                SizedBox(width: 40, child: Text(_fmt(app.position), textAlign: TextAlign.right, style: const TextStyle(color: AuraColors.muted2, fontSize: 10))),
                Expanded(child: Slider(value: prog.isNaN ? 0.0 : prog, onChanged: t == null ? null : (double v) => app.seekFraction(v))),
                SizedBox(width: 40, child: Text(_fmt(app.duration), style: const TextStyle(color: AuraColors.muted2, fontSize: 10))),
              ]),
            ]);
          }

          return Row(crossAxisAlignment: CrossAxisAlignment.center, children: <Widget>[
            Expanded(flex: 3, child: trackInfo),
            const SizedBox(width: 12),
            Expanded(flex: 5, child: Center(child: controls)),
            const SizedBox(width: 12),
            Expanded(
              flex: 3,
              child: Row(mainAxisAlignment: MainAxisAlignment.end, children: <Widget>[
                if (app.beatBuddyEnabled && t != null && app.playing) ...<Widget>[
                  const SizedBox(width: 8),
                  _BeatBuddyBars(hue: hue),
                  const SizedBox(width: 10),
                ],
                IconButton(onPressed: t == null ? null : onExpand, icon: const Icon(Icons.open_in_full_rounded, size: 18), tooltip: 'Ver en pantalla completa'),
                IconButton(
                  onPressed: app.toggleMiniPlayer,
                  icon: Icon(app.miniPlayerMode ? Icons.unfold_more_rounded : Icons.unfold_less_rounded, size: 18),
                  tooltip: app.miniPlayerMode ? 'Modo normal' : 'Modo compacto',
                ),
                const SizedBox(width: 4),
                IconButton(
                  onPressed: t == null ? null : app.toggleMute,
                  icon: Icon(
                    app.muted ? Icons.volume_off_rounded : Icons.volume_up_rounded,
                    size: 18,
                  ),
                  color: AuraColors.muted,
                  tooltip: app.muted ? 'Activar sonido' : 'Silenciar',
                ),
                SizedBox(width: 120, child: Slider(value: app.volume, min: 0, max: 100, onChanged: (double v) => app.setVolume(v))),
              ]),
            ),
          ]);
        },
      ),
    );
  }
}

class _NowPlayingSide extends StatefulWidget {
  const _NowPlayingSide({
    required this.track,
    required this.position,
    required this.hue,
    this.compact = false,
  });
  final Track track;
  final Duration position;
  final Color hue;
  /// En móvil, sustituye los chips por iconos para no robar alto al karaoke.
  final bool compact;
  @override
  State<_NowPlayingSide> createState() => _NowPlayingSideState();
}

class _NowPlayingSideState extends State<_NowPlayingSide> {
  int _tab = 1; // 0 cola, 1 letras, 2 info
  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AuraColors.surface.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AuraColors.line),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
        if (widget.compact)
          Row(children: <Widget>[
            _iconTab(Icons.queue_music_rounded, 'Cola', 0),
            const SizedBox(width: 8),
            _iconTab(Icons.lyrics_rounded, 'Letras', 1),
            const SizedBox(width: 8),
            _iconTab(Icons.info_outline_rounded, 'Info', 2),
            const Spacer(),
          ])
        else
          Wrap(spacing: 8, runSpacing: 8, children: <Widget>[
            _seg('Cola', 0),
            _seg('Letras', 1),
            _seg('Info', 2),
          ]),
        SizedBox(height: widget.compact ? 4 : 10),
        Expanded(child: _tab == 0 ? _queue(app) : _tab == 1 ? _NowPlayingLyrics(track: widget.track, position: widget.position, hue: widget.hue) : _info(widget.track)),
      ]),
    );
  }

  Widget _seg(String label, int i) {
    final bool on = _tab == i;
    return ChoiceChip(
      label: Text(label),
      selected: on,
      onSelected: (_) => setState(() => _tab = i),
      selectedColor: widget.hue.withValues(alpha: 0.18),
      labelStyle: TextStyle(color: on ? AuraColors.text : AuraColors.muted, fontWeight: FontWeight.w600, fontSize: 12),
      side: BorderSide(color: on ? widget.hue.withValues(alpha: 0.5) : AuraColors.line),
      backgroundColor: AuraColors.surface2,
      showCheckmark: false,
    );
  }

  Widget _iconTab(IconData icon, String label, int i) {
    final bool on = _tab == i;
    return Tooltip(
      message: label,
      child: IconButton(
        onPressed: () => setState(() => _tab = i),
        icon: Icon(icon, size: 20, color: on ? widget.hue : AuraColors.muted),
        visualDensity: VisualDensity.compact,
        padding: const EdgeInsets.all(8),
        constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
        style: IconButton.styleFrom(
          backgroundColor: on
              ? widget.hue.withValues(alpha: 0.14)
              : AuraColors.surface2,
        ),
      ),
    );
  }

  Widget _queue(AppState app) {
    final q = app.queue;
    if (q.isEmpty) return const Center(child: Text('La cola está vacía.', style: TextStyle(color: AuraColors.muted)));
    return ReorderableListView.builder(
      buildDefaultDragHandles: false,
      itemCount: q.length,
      // ignore: deprecated_member_use
      onReorder: (oldIndex, newIndex) {
        if (newIndex > oldIndex) newIndex -= 1;
        app.moveQueueItem(oldIndex, newIndex);
      },
      itemBuilder: (context, i) {
        final t = q[i];
        final bool active = app.current?.id == t.id;
        return ListTile(
          key: ValueKey('-'),
          dense: true,
          contentPadding: EdgeInsets.zero,
          leading: ReorderableDragStartListener(index: i, child: const Icon(Icons.drag_handle_rounded, color: AuraColors.muted2, size: 18)),
          title: Text(t.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: active ? widget.hue : AuraColors.text, fontSize: 12, fontWeight: active ? FontWeight.w700 : FontWeight.w500)),
          subtitle: Text(t.artist, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: AuraColors.muted2, fontSize: 11)),
          onTap: () => app.playFromQueue(i),
          trailing: IconButton(icon: const Icon(Icons.close_rounded, size: 16, color: AuraColors.muted2), onPressed: () => app.removeFromQueue(t.id)),
        );
      },
    );
  }

  Widget _info(Track t) {
    Widget row(String k, String v) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
        SizedBox(width: 90, child: Text(k, style: const TextStyle(color: AuraColors.muted2, fontSize: 12))),
        Expanded(child: Text(v, style: const TextStyle(color: AuraColors.text, fontSize: 12))),
      ]),
    );
    return ListView(children: <Widget>[
      row('Título', t.title),
      row('Artista', t.artist),
      row('Álbum', t.album),
      row('Formato', t.format),
      row('Duración', t.durationLabel),
      row('Archivo', t.localPath ?? '-'),
      row('Calidad', '${t.format} • local'),
      row('Letras', (t.lyrics ?? '').trim().isEmpty ? 'No incrustadas' : 'Incrustadas'),
    ]);
  }
}

class _NowPlayingLyrics extends StatefulWidget {
  const _NowPlayingLyrics({required this.track, required this.position, required this.hue});
  final Track track;
  final Duration position;
  final Color hue;
  @override
  State<_NowPlayingLyrics> createState() => _NowPlayingLyricsState();
}

class _NowPlayingLyricsState extends State<_NowPlayingLyrics> {
  static const Duration _highlightAnim = Duration(milliseconds: 80);
  final ScrollController _sc = ScrollController();
  final List<GlobalKey> _lineKeys = <GlobalKey>[];
  int _lastActive = -1;

  @override
  void dispose() { _sc.dispose(); super.dispose(); }

  @override
  void didUpdateWidget(covariant _NowPlayingLyrics oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.track.id != widget.track.id) {
      _lastActive = -1;
      if (_sc.hasClients) _sc.jumpTo(0);
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final String? raw = widget.track.lyrics?.trim();
    final bool hasRealLyrics = raw != null && raw.isNotEmpty;
    final ({List<LyricLine> lines, bool timed}) parsed = hasRealLyrics
        ? _parseLyrics(raw, widget.track.duration)
        : (lines: _fallbackLyrics(widget.track), timed: true);
    final List<LyricLine> lines = parsed.lines;
    ensureLyricLineKeys(_lineKeys, lines.length);
    final Duration adj = widget.position + Duration(milliseconds: (app.lyricsOffsetSec * 1000).round());
    int active = 0;
    for (int i = 0; i < lines.length; i++) { if (adj >= lines[i].time) active = i; }
    if (active != _lastActive) {
      _lastActive = active;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!_sc.hasClients || active >= _lineKeys.length) return;
        final BuildContext? lineContext = _lineKeys[active].currentContext;
        if (lineContext == null) return;
        Scrollable.ensureVisible(
          lineContext,
          alignment: 0.35,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
        );
      });
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
      Row(children: <Widget>[
        Icon(Icons.lyrics_rounded, color: widget.hue, size: 18),
        const SizedBox(width: 8),
        const Text('Letras', style: TextStyle(color: AuraColors.text, fontSize: 14, fontWeight: FontWeight.w700)),
        const Spacer(),
        IconButton(tooltip: '-0.2s', onPressed: () => app.setLyricsOffset(app.lyricsOffsetSec - 0.2), icon: const Icon(Icons.remove_circle_outline_rounded, size: 18)),
        Text('s', style: const TextStyle(color: AuraColors.muted2, fontSize: 11)),
        IconButton(tooltip: '+0.2s', onPressed: () => app.setLyricsOffset(app.lyricsOffsetSec + 0.2), icon: const Icon(Icons.add_circle_outline_rounded, size: 18)),
      ]),
      const SizedBox(height: 4),
      Text(
        !hasRealLyrics
            ? 'Vista en vivo (sin letra sincronizada incrustada)'
            : (parsed.timed
                ? 'Incrustadas en el archivo'
                : 'Incrustadas · seguimiento estimado'),
        style: const TextStyle(color: AuraColors.muted2, fontSize: 11),
      ),
      const SizedBox(height: 10),
      Expanded(child: ListView.builder(
        controller: _sc,
        itemCount: lines.length,
        itemBuilder: (BuildContext context, int i) {
          final bool on = i == active;
          final Duration start = lines[i].time;
          final Duration end = i + 1 < lines.length
              ? lines[i + 1].time
              : start + const Duration(seconds: 4);
          final double progress = on && end > start
              ? ((adj - start).inMilliseconds / (end - start).inMilliseconds).clamp(0.0, 1.0)
              : (on ? 1.0 : 0.0);
          final String text = lines[i].text;
          final int cut = (text.length * progress).round();
          return AnimatedContainer(
            key: _lineKeys[i],
            duration: _highlightAnim,
            curve: Curves.easeOut,
            margin: EdgeInsets.symmetric(vertical: on ? 6 : 2),
            padding: EdgeInsets.symmetric(horizontal: on ? 10 : 6, vertical: on ? 9 : 6),
            decoration: BoxDecoration(
              color: on ? widget.hue.withValues(alpha: 0.12) : Colors.transparent,
              borderRadius: BorderRadius.circular(12),
              border: Border(
                left: BorderSide(color: on ? widget.hue : Colors.transparent, width: on ? 3 : 0),
              ),
            ),
            child: AnimatedDefaultTextStyle(
              duration: _highlightAnim,
              style: TextStyle(
                color: on ? AuraColors.text : AuraColors.muted2.withValues(alpha: 0.7),
                fontSize: on ? 17 : 14,
                fontWeight: on ? FontWeight.w800 : FontWeight.w500,
                height: 1.4,
              ),
              child: Text.rich(TextSpan(children: <InlineSpan>[
                if (on && cut > 0)
                  TextSpan(
                    text: text.substring(0, cut),
                    style: TextStyle(color: widget.hue, fontWeight: FontWeight.w800),
                  ),
                TextSpan(text: on ? text.substring(cut) : text),
              ])),
            ),
          );
        },
      )),
    ]);
  }

  static ({List<LyricLine> lines, bool timed}) _parseLyrics(
    String raw,
    Duration trackDuration,
  ) {
    List<LyricLine> out = <LyricLine>[];
    bool timed = false;
    final RegExp tag = RegExp(r'\[(\d{1,2}):(\d{2})(?:[.:](\d{1,3}))?\]');
    for (final String line in raw.split(RegExp(r'\r?\n'))) {
      final Iterable<RegExpMatch> matches = tag.allMatches(line);
      final String text = line.replaceAll(tag, '').trim();
      if (text.isEmpty) continue;
      if (matches.isEmpty) {
        out.add(LyricLine(Duration.zero, text));
        continue;
      }
      for (final RegExpMatch m in matches) {
        final int min = int.tryParse(m.group(1) ?? '0') ?? 0;
        final int sec = int.tryParse(m.group(2) ?? '0') ?? 0;
        final String msRaw = (m.group(3) ?? '0').padRight(3, '0');
        final int ms = int.tryParse(msRaw.substring(0, 3)) ?? 0;
        final Duration time = Duration(minutes: min, seconds: sec, milliseconds: ms);
        if (time > Duration.zero) timed = true;
        out.add(LyricLine(time, text));
      }
    }
    out.sort((LyricLine a, LyricLine b) => a.time.compareTo(b.time));
    if (out.isEmpty) {
      return (lines: <LyricLine>[const LyricLine(Duration.zero, 'Sin letras disponibles.')], timed: false);
    }
    // Letras sin marcas de tiempo: reparte las líneas a lo largo de la pista
    // para que el resaltado avance como un karaoke estimado.
    if (!timed) {
      final int totalMs = trackDuration > Duration.zero
          ? trackDuration.inMilliseconds
          : out.length * 4000;
      final double step = totalMs / out.length;
      out = <LyricLine>[
        for (int i = 0; i < out.length; i++)
          LyricLine(Duration(milliseconds: (i * step).round()), out[i].text),
      ];
    }
    return (lines: out, timed: timed);
  }

  static List<LyricLine> _fallbackLyrics(Track t) {
    return <LyricLine>[
      LyricLine(Duration.zero, t.title),
      const LyricLine(Duration(seconds: 5), 'Reproduciendo desde tu biblioteca local'),
      LyricLine(const Duration(seconds: 10), 'Artista: ${t.artist}'),
      LyricLine(const Duration(seconds: 15), 'Álbum: ${t.album}'),
      const LyricLine(Duration(seconds: 20), 'Agrega letras incrustadas para ver sincronización real.'),
    ];
  }
}

class _NowPlayingScreen extends StatelessWidget {
  const _NowPlayingScreen({
    required this.track,
    required this.playing,
    required this.position,
    required this.duration,
    required this.hue,
    required this.volume,
    required this.showLyrics,
    required this.onToggleLyrics,
    required this.onToggle,
    required this.onSeek,
    required this.onNext,
    required this.onPrev,
    required this.onVolume,
    required this.onClose,
  });
  final Track track;
  final bool playing;
  final Duration position;
  final Duration duration;
  final Color hue;
  final double volume;
  final bool showLyrics;
  final VoidCallback onToggleLyrics;
  final VoidCallback onToggle;
  final ValueChanged<double> onSeek;
  final VoidCallback onNext;
  final VoidCallback onPrev;
  final ValueChanged<double> onVolume;
  final VoidCallback onClose;
  @override
  Widget build(BuildContext context) {
    final double prog = (duration.inMilliseconds <= 0)
        ? 0.0
        : (position.inMilliseconds / duration.inMilliseconds).clamp(0.0, 1.0);
    final Size size = MediaQuery.sizeOf(context);
    final bool wide = size.width >= 980;
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: <Color>[
              hue.withValues(alpha: 0.22),
              const Color(0xFF0A0D12),
              const Color(0xFF0A0D12),
            ],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 14),
            child: Column(
              children: <Widget>[
                Row(
                  children: <Widget>[
                    IconButton(
                      onPressed: onClose,
                      icon: const Icon(
                        Icons.keyboard_arrow_down_rounded,
                        size: 28,
                      ),
                    ),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        'Ahora suena',
                        style: TextStyle(
                          color: AuraColors.text,
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    if (wide) ...<Widget>[
                      Text(
                        track.format,
                        style: const TextStyle(
                          color: AuraColors.muted2,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(width: 8),
                    ],
                    Tooltip(
                      message: showLyrics ? 'Ocultar letras' : 'Mostrar letras',
                      child: TextButton.icon(
                        onPressed: onToggleLyrics,
                        icon: Icon(
                          Icons.lyrics_rounded,
                          size: 18,
                          color: showLyrics ? hue : AuraColors.muted,
                        ),
                        label: Text(
                          showLyrics ? 'Letras: sí' : 'Letras: no',
                          style: TextStyle(
                            color: showLyrics ? hue : AuraColors.muted,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        style: TextButton.styleFrom(
                          backgroundColor: showLyrics
                              ? hue.withValues(alpha: 0.12)
                              : AuraColors.surface.withValues(alpha: 0.6),
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          minimumSize: const Size(0, 40),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Expanded(
                  child: wide
                      ? (showLyrics
                          ? Row(
                              children: <Widget>[
                                Expanded(child: _bigCover(track, hue)),
                                const SizedBox(width: 28),
                                Expanded(
                                  child: _NowPlayingSide(
                                    track: track,
                                    position: position,
                                    hue: hue,
                                  ),
                                ),
                              ],
                            )
                          : Center(
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(
                                  maxWidth: 560,
                                  maxHeight: 520,
                                ),
                                child: FittedBox(
                                  fit: BoxFit.contain,
                                  child: _bigCover(track, hue),
                                ),
                              ),
                            ))
                      : LayoutBuilder(
                          builder: (BuildContext context, BoxConstraints constraints) {
                            // Sin letras, la portada usa todo el espacio disponible;
                            // con letras, se reserva una franja compacta para la
                            // portada y el resto crece para el karaoke.
                            if (!showLyrics) {
                              return Center(
                                child: FittedBox(
                                  fit: BoxFit.contain,
                                  child: _bigCover(track, hue),
                                ),
                              );
                            }
                            final double available = constraints.maxHeight.isFinite
                                ? constraints.maxHeight
                                : 520.0;
                            final double coverHeight =
                                (available * 0.26).clamp(96.0, 160.0);
                            return Column(
                              children: <Widget>[
                                SizedBox(
                                  height: coverHeight,
                                  child: FittedBox(
                                    fit: BoxFit.contain,
                                    child: _bigCover(track, hue),
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Expanded(
                                  child: _NowPlayingSide(
                                    track: track,
                                    position: position,
                                    hue: hue,
                                    compact: true,
                                  ),
                                ),
                              ],
                            );
                          },
                        ),
                ),
                const SizedBox(height: 14),
                Text(
                  track.title,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: AuraColors.text,
                    fontSize: wide ? 26 : 22,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.5,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  '${track.artist} · ${track.album}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: AuraColors.muted, fontSize: 14),
                ),
                const SizedBox(height: 14),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 760),
                  child: Column(
                    children: <Widget>[
                      Slider(value: prog.isNaN ? 0.0 : prog, onChanged: onSeek),
                      Row(
                        children: <Widget>[
                          Text(
                            _fmt(position),
                            style: const TextStyle(
                              color: AuraColors.muted2,
                              fontSize: 11,
                            ),
                          ),
                          const Spacer(),
                          Text(
                            _fmt(duration),
                            style: const TextStyle(
                              color: AuraColors.muted2,
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: <Widget>[
                          IconButton(
                            onPressed: onPrev,
                            icon: const Icon(
                              Icons.skip_previous_rounded,
                              size: 30,
                            ),
                          ),
                          const SizedBox(width: 8),
                          _PlayButton(
                            playing: playing,
                            onTap: onToggle,
                            hue: hue,
                            size: 64,
                          ),
                          const SizedBox(width: 8),
                          IconButton(
                            onPressed: onNext,
                            icon: const Icon(Icons.skip_next_rounded, size: 30),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: <Widget>[
                          const Icon(
                            Icons.volume_down_rounded,
                            color: AuraColors.muted,
                          ),
                          SizedBox(
                            width: 220,
                            child: Slider(
                              value: volume,
                              min: 0,
                              max: 100,
                              onChanged: onVolume,
                            ),
                          ),
                          const Icon(
                            Icons.volume_up_rounded,
                            color: AuraColors.muted,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _bigCover(Track t, Color hue) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        gradient: LinearGradient(
          colors: <Color>[
            hue.withValues(alpha: 0.55),
            const Color(0xFF1A2230),
            AuraColors.surface2,
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        border: Border.all(color: AuraColors.line),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: hue.withValues(alpha: 0.25),
            blurRadius: 60,
            spreadRadius: 4,
          ),
        ],
      ),
      child: Stack(
        children: <Widget>[
          Positioned(
            right: -40,
            top: -40,
            child: Container(
              width: 220,
              height: 220,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: hue.withValues(alpha: 0.14),
              ),
            ),
          ),
          Positioned(
            left: 24,
            bottom: 24,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.25),
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                t.album,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
          Center(
            child: () {
              final String? art = t.artworkPath;
              final bool hasArt = art != null && art.isNotEmpty && File(art).existsSync();
              if (hasArt) {
                return ClipRRect(
                  borderRadius: BorderRadius.circular(24),
                  child: Image.file(
                    File(art),
                    width: 220,
                    height: 220,
                    fit: BoxFit.cover,
                    errorBuilder: (context, error, stackTrace) => Icon(
                      t.kind == MediaKind.podcast
                          ? Icons.mic_rounded
                          : (t.kind == MediaKind.recording
                                ? Icons.graphic_eq_rounded
                                : Icons.music_note_rounded),
                      size: 120,
                      color: Colors.white.withValues(alpha: 0.92),
                    ),
                  ),
                );
              }
              return Icon(
                t.kind == MediaKind.podcast
                    ? Icons.mic_rounded
                    : (t.kind == MediaKind.recording
                          ? Icons.graphic_eq_rounded
                          : Icons.music_note_rounded),
                size: 120,
                color: Colors.white.withValues(alpha: 0.92),
              );
            }(),
          ),
        ],
      ),
    );
  }

}


void _playCardTracks(BuildContext context, PlaylistCard card) {
  final AppState app = AppScope.read(context);
  final Map<String, Track> byId = <String, Track>{
    for (final Track t in app.tracks) t.id: t,
  };
  final List<Track> list = <Track>[
    for (final String id in card.trackIds)
      if (byId[id] != null) byId[id]!,
  ];
  if (list.isEmpty) return;
  app.playTrack(list.first, contextList: list);
}

Future<void> _createPlaylistDialog(BuildContext context, AppState app) async {
  final TextEditingController c = TextEditingController();
  final String? name = await showDialog<String>(
    context: context,
    builder: (BuildContext context) => AlertDialog(
      title: const Text('Nueva lista'),
      content: TextField(controller: c, autofocus: true, decoration: const InputDecoration(hintText: 'Nombre de la lista')),
      actions: <Widget>[
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
        FilledButton(onPressed: () => Navigator.pop(context, c.text.trim()), child: const Text('Crear')),
      ],
    ),
  );
  if (name != null && name.isNotEmpty) await app.createPlaylist(name);
}

Future<void> _addToPlaylistDialog(BuildContext context, AppState app, Track track) async {
  await showModalBottomSheet<void>(
    context: context,
    backgroundColor: AuraColors.surface,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
    builder: (BuildContext context) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
          const Text('Agregar a lista', style: TextStyle(color: AuraColors.text, fontSize: 16, fontWeight: FontWeight.w700)),
          const SizedBox(height: 10),
          if (app.playlists.isEmpty)
            const Padding(padding: EdgeInsets.all(8), child: Text('No hay listas. Crea una primero.', style: TextStyle(color: AuraColors.muted)))
          else
            ...app.playlists.map((p) => ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.queue_music_rounded, color: AuraColors.muted),
              title: Text(p.name, style: const TextStyle(color: AuraColors.text)),
              subtitle: Text(_tracksLabel(p.trackIds.length), style: const TextStyle(color: AuraColors.muted2, fontSize: 11)),
              onTap: () async { await app.addToPlaylist(p.id, track.id); if (context.mounted) Navigator.pop(context); },
            )),
          const SizedBox(height: 6),
          TextButton.icon(onPressed: () { Navigator.pop(context); _createPlaylistDialog(context, app); }, icon: const Icon(Icons.add_rounded), label: const Text('Nueva lista')),
        ]),
      ),
    ),
  );
}

Future<void> _showPlaylistsSheet(BuildContext context, AppState app, Color hue, void Function(Track, List<Track>) onPlay) async {
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AuraColors.surface,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
    builder: (BuildContext context) {
      return AppScope(
        state: app,
        child: Builder(builder: (BuildContext context) {
          final AppState a = AppScope.of(context);
          final List<PlaylistCard> pls = a.playlists;
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
              child: SizedBox(
                height: 420,
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
                  Row(children: <Widget>[
                    Icon(Icons.queue_music_rounded, color: hue),
                    const SizedBox(width: 8),
                    const Expanded(child: Text('Listas', style: TextStyle(color: AuraColors.text, fontSize: 18, fontWeight: FontWeight.w800))),
                    TextButton.icon(onPressed: () => _createPlaylistDialog(context, a), icon: const Icon(Icons.add_rounded, size: 18), label: const Text('Nueva')),
                  ]),
                  const SizedBox(height: 8),
                  if (pls.isEmpty)
                    const Expanded(child: Center(child: Text('No hay listas aún. Crea una con "Nueva".', style: TextStyle(color: AuraColors.muted))))
                  else
                    Expanded(
                      child: ListView.separated(
                        itemCount: pls.length,
                        separatorBuilder: (context, index) => const Divider(color: AuraColors.line, height: 1),
                        itemBuilder: (BuildContext context, int i) {
                          final PlaylistCard p = pls[i];
                          final List<Track> tracks = <Track>[];
                          for (final String id in p.trackIds) {
                            for (final Track tr in a.tracks) { if (tr.id == id) { tracks.add(tr); break; } }
                          }
                          final Color ph = _hueForIndex(p.accentIndex);
                          return ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: Container(width: 40, height: 40, decoration: BoxDecoration(color: ph.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(10)), child: Icon(Icons.queue_music_rounded, color: ph)),
                            title: Text(p.name, style: const TextStyle(color: AuraColors.text, fontWeight: FontWeight.w600)),
                            subtitle: Text(p.description.isEmpty ? _tracksLabel(tracks.length) : p.description, style: const TextStyle(color: AuraColors.muted2, fontSize: 12)),
                            onTap: tracks.isEmpty ? null : () { Navigator.pop(context); onPlay(tracks.first, tracks); },
                            trailing: Wrap(spacing: 4, children: <Widget>[
                              IconButton(tooltip: 'Reproducir', onPressed: tracks.isEmpty ? null : () { Navigator.pop(context); onPlay(tracks.first, tracks); }, icon: const Icon(Icons.play_arrow_rounded)),
                              IconButton(tooltip: 'Eliminar', onPressed: (p.id == 'p_fav' || p.id == 'p_rec') ? null : () async { await a.deletePlaylist(p.id); }, icon: const Icon(Icons.delete_outline_rounded, color: AuraColors.muted)),
                            ]),
                          );
                        },
                      ),
                    ),
                ]),
              ),
            ),
          );
        }),
      );
    },
  );
}
class _GlowOrb extends StatelessWidget {
  const _GlowOrb({required this.color, required this.size});
  final Color color; final double size;
  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Container(
        width: size, height: size,
        decoration: BoxDecoration(shape: BoxShape.circle, gradient: RadialGradient(colors: <Color>[color, color.withValues(alpha: 0.0)])),
      ),
    );
  }
}

class _StatusBanner extends StatelessWidget {
  const _StatusBanner({
    required this.message,
    required this.isError,
    required this.onClose,
  });
  final String message;
  final bool isError;
  final VoidCallback onClose;
  @override
  Widget build(BuildContext context) {
    final Color c = isError ? AuraColors.rose : AuraColors.teal;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: c.withValues(alpha: 0.35)),
      ),
      child: Row(
        children: <Widget>[
          Icon(
            isError ? Icons.error_outline_rounded : Icons.info_outline_rounded,
            color: c,
            size: 18,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                color: c,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          IconButton(
            onPressed: onClose,
            icon: const Icon(Icons.close_rounded, size: 18),
            color: c,
            tooltip: 'Cerrar',
          ),
        ],
      ),
    );
  }
}

/* ================= MOBILE NAV + SCROLL ================= */
class _MobileNav extends StatelessWidget {
  const _MobileNav({required this.index, required this.onSelect});
  final int index;
  final ValueChanged<int> onSelect;
  @override
  Widget build(BuildContext context) {
    return NavigationBar(
      selectedIndex: index,
      onDestinationSelected: onSelect,
      height: 64,
      backgroundColor: const Color(0xFF111720),
      indicatorColor: auraSections[index].hue.withValues(alpha: 0.18),
      labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
      destinations: <Widget>[
        for (final AuraSection s in auraSections)
          NavigationDestination(icon: Icon(s.icon, size: 22), label: s.label),
      ],
    );
  }
}

class AuraScrollBehavior extends MaterialScrollBehavior {
  const AuraScrollBehavior();
  @override
  Widget buildScrollbar(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) {
    switch (axisDirectionToAxis(details.direction)) {
      case Axis.horizontal:
        return child;
      case Axis.vertical:
        return Scrollbar(
          controller: details.controller,
          interactive: true,
          thickness: 4,
          radius: const Radius.circular(99),
          child: child,
        );
    }
  }
}
