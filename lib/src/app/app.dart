import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:permission_handler/permission_handler.dart';

import '../screens/home_shell.dart';
import '../services/library_service.dart';
import '../state/app_state.dart';
import '../theme/aura_theme.dart';
import '../widgets/aura_mark.dart';
import 'app_scope.dart';

class AuraMediaApp extends StatefulWidget {
  const AuraMediaApp({
    super.key,
    this.state,
    this.splashDuration = const Duration(seconds: 8),
  });
  final AppState? state;

  /// Duración del splash de inicio con la marca AuraWave.
  final Duration splashDuration;

  @override
  State<AuraMediaApp> createState() => _AuraMediaAppState();
}

class _AuraMediaAppState extends State<AuraMediaApp> {
  late final AppState _state = widget.state ?? AppState(LibraryService());
  bool _init = false;
  bool _splashShown = false;
  bool _splashFading = false;
  Timer? _splashTimer;
  Timer? _splashHideTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _ensureNotifications());
    _init = widget.state != null;
    if (widget.splashDuration > Duration.zero) {
      _splashShown = true;
      _splashTimer = Timer(widget.splashDuration, () {
        if (!mounted) return;
        setState(() => _splashFading = true);
        _splashHideTimer = Timer(const Duration(milliseconds: 420), () {
          if (mounted) setState(() => _splashShown = false);
        });
      });
    }
    if (!_init) {
      _state.init().then((_) {
        if (mounted) setState(() => _init = true);
      });
    }
  }

  @override
  void dispose() {
    _splashTimer?.cancel();
    _splashHideTimer?.cancel();
    if (widget.state == null) _state.dispose();
    super.dispose();
  }

  /// Android 13+ exige permiso en tiempo de ejecución para mostrar la
  /// notificación MediaStyle con los controles de la pantalla bloqueada.
  Future<void> _ensureNotifications() async {
    if (!Platform.isAndroid) return;
    final PermissionStatus status = await Permission.notification.request();
    if (status.isGranted || !mounted) return;
    showDialog<void>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: const Text('Notificaciones desactivadas'),
        content: const Text(
          'Activa las notificaciones de AuraMedia para controlar la música '
          'con la pantalla bloqueada.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Ahora no'),
          ),
          TextButton(
            onPressed: () {
              Navigator.of(context).pop();
              openAppSettings();
            },
            child: const Text('Abrir ajustes'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AppScope(
      state: _state,
      // skinRevision cambia al cambiar la piel para reconstruir el tema.
      child: ListenableBuilder(
        listenable: skinRevision,
        builder: (BuildContext context, _) {
          return MaterialApp(
            title: 'AuraMedia',
            debugShowCheckedModeBanner: false,
            theme: buildAuraTheme(),
            home: Stack(
              fit: StackFit.expand,
              children: <Widget>[
                _init ? const HomeShell() : const _BootScreen(),
                if (_splashShown)
                  AnimatedOpacity(
                    opacity: _splashFading ? 0.0 : 1.0,
                    duration: const Duration(milliseconds: 420),
                    curve: Curves.easeOut,
                    child: const _SplashScreen(),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// Splash de inicio: fondo de marca, la marca AuraWave, el nombre y el lema.
class _SplashScreen extends StatelessWidget {
  const _SplashScreen();
  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: <Color>[
            const Color(0xFF101827),
            AuraColors.bg,
            const Color(0xFF070A10),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      alignment: Alignment.center,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          const AuraMark(size: 132, showGlow: true),
          const SizedBox(height: 24),
          Text(
            'AuraMedia',
            style: TextStyle(
              color: AuraColors.text,
              fontSize: 32,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.5,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            'Tu música, tu ritmo',
            style: TextStyle(
              color: AuraColors.muted,
              fontSize: 14,
              letterSpacing: 2.4,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 34),
          SizedBox(
            width: 150,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(99),
              child: LinearProgressIndicator(
                minHeight: 3,
                color: AuraColors.teal,
                backgroundColor: AuraColors.surface2,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _BootScreen extends StatelessWidget {
  const _BootScreen();
  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      backgroundColor: Color(0xFF0A0D12),
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            SizedBox(
              width: 42,
              height: 42,
              child: CircularProgressIndicator(
                strokeWidth: 3,
                color: Color(0xFF2EC6B2),
              ),
            ),
            SizedBox(height: 16),
            Text(
              'Cargando AuraMedia...',
              style: TextStyle(color: Color(0xFFA2AEBC), fontSize: 14),
            ),
          ],
        ),
      ),
    );
  }
}
