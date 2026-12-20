import "dart:async";
import "dart:convert";
import "dart:io";

import "package:flutter/foundation.dart";
import "package:http/http.dart" as http;
import "package:path/path.dart" as p;
import "package:youtube_explode_dart/youtube_explode_dart.dart";

import "../models/youtube_result.dart";
import "youtube_search_parser.dart";

class YoutubeAudioService {
  final YoutubeExplode _yt = YoutubeExplode();

  /// yt-dlp is an optional helper available on desktop only.
  static bool get _isDesktop =>
      Platform.isWindows || Platform.isLinux || Platform.isMacOS;

  /// VisionOS client identifier used to obtain plain (non-ciphered) audio URLs
  /// from the Innertube player API on every platform.
  static const String _visionosUa =
      'Mozilla/5.0 (Macintosh; Intel Mac OS X 15_7_3) AppleWebKit/605.1.15 '
      '(KHTML, like Gecko) Version/26.0 Safari/605.1.15';
  static const String _androidUa =
      'com.google.android.youtube/19.09.37 (Linux; U; Android 11) gzip';

  final HttpClient _http = HttpClient()
    ..connectionTimeout = const Duration(seconds: 20);

  final Map<String, String> _cookies = <String, String>{};
  String? _visitorData;
  DateTime? _sessionAt;

  /// Whether [q] is a direct YouTube link (watch, playlist, youtu.be...).
  static bool looksLikeYoutubeUrl(String q) {
    final Uri? uri = Uri.tryParse(q.trim());
    if (uri == null || !(uri.isScheme('http') || uri.isScheme('https'))) {
      return false;
    }
    final String host = uri.host.toLowerCase();
    return host.contains('youtu.be') ||
        host.contains('youtube.com') ||
        host.contains('youtube-nocookie.com');
  }

  /// Resolves a pasted YouTube URL into playable results: a playlist link
  /// expands to its videos, a single video link returns that video, and any
  /// other shape falls back to yt-dlp (desktop only).
  Future<List<YoutubeAudioResult>> _resolveUrl(
    String url, {
    int limit = 12,
  }) async {
    final Uri uri = Uri.parse(url.trim());
    final String host = uri.host.toLowerCase();
    String videoId = '';
    if (host.contains('youtu.be')) {
      if (uri.pathSegments.isNotEmpty) videoId = uri.pathSegments.first;
    } else if (uri.path.startsWith('/watch')) {
      videoId = uri.queryParameters['v'] ?? '';
    } else if (uri.path.startsWith('/shorts/') ||
        uri.path.startsWith('/live/') ||
        uri.path.startsWith('/embed/')) {
      if (uri.pathSegments.length > 1) videoId = uri.pathSegments[1];
    }
    final String playlistId = uri.queryParameters['list'] ?? '';

    if (playlistId.isNotEmpty && videoId.isEmpty) {
      try {
        final List<YoutubeAudioResult> out =
            await _resolvePlaylistViaInnertube(playlistId, limit: limit);
        if (out.isNotEmpty) return out;
      } catch (e) {
        debugPrint("[AuraMedia][YouTube] playlist Innertube falló: $e");
      }
      try {
        final List<YoutubeAudioResult> out = <YoutubeAudioResult>[];
        await for (final Video v
            in _yt.playlists.getVideos(PlaylistId(playlistId))) {
          out.add(
            YoutubeAudioResult(
              id: v.id.value,
              title: v.title,
              author: v.author,
              duration: v.duration ?? Duration.zero,
              thumbnailUrl: _thumbUrl(v),
              url: v.url,
            ),
          );
          if (out.length >= limit) break;
        }
        if (out.isNotEmpty) return out;
      } catch (e) {
        debugPrint("[AuraMedia][YouTube] playlist explode fall�: $e");
      }
    } else if (videoId.isNotEmpty) {
      try {
        final Video v = await _yt.videos.get(videoId);
        return <YoutubeAudioResult>[
          YoutubeAudioResult(
            id: v.id.value,
            title: v.title,
            author: v.author,
            duration: v.duration ?? Duration.zero,
            thumbnailUrl: _thumbUrl(v),
            url: v.url,
          ),
        ];
      } catch (e) {
        debugPrint("[AuraMedia][YouTube] video explode fall�: $e");
      }
    }

    if (_isDesktop) {
      try {
        final List<YoutubeAudioResult> out = await _ytdlpDump(
          <String>[url],
          limit: limit,
        );
        if (out.isNotEmpty) return out;
      } catch (e) {
        debugPrint("[AuraMedia][YouTube] URL yt-dlp fall�: $e");
      }
    }
    throw Exception(
      'No se pudo leer el enlace de YouTube. '
      'Comprueba que sea una URL v�lida de v�deo o playlist.',
    );
  }

  Future<List<YoutubeAudioResult>> search(
    String query, {
    int limit = 12,
  }) async {
    final String q = query.trim();
    if (q.isEmpty) return <YoutubeAudioResult>[];
    // Enlace directo (watch / playlist / youtu.be): se resuelve como tal en
    // lugar de tratarlo como texto de búsqueda.
    if (looksLikeYoutubeUrl(q)) {
      return _resolveUrl(q, limit: limit);
    }
    final List<String> errors = <String>[];

    // 1) Innertube JSON API: pure Dart, works on Android/iOS and survives
    // YouTube HTML markup changes.
    try {
      final List<YoutubeAudioResult> results = await _searchViaInnertube(
        q,
        limit: limit,
      );
      if (results.isNotEmpty) return results;
      errors.add("Innertube: sin resultados");
    } catch (e) {
      errors.add("Innertube: $e");
      debugPrint("[AuraMedia][YouTube] búsqueda Innertube falló: $e");
    }

    // 2) youtube_explode (parses the search web page).
    try {
      final VideoSearchList results = await _yt.search.search(q);
      final List<YoutubeAudioResult> out = <YoutubeAudioResult>[];
      for (final Video v in results) {
        if (out.length >= limit) break;
        out.add(
          YoutubeAudioResult(
            id: v.id.value,
            title: v.title,
            author: v.author,
            duration: v.duration ?? Duration.zero,
            thumbnailUrl: _thumbUrl(v),
            url: v.url,
          ),
        );
      }
      if (out.isNotEmpty) return out;
      errors.add("youtube_explode: sin resultados");
    } catch (e) {
      errors.add("youtube_explode: $e");
      debugPrint("[AuraMedia][YouTube] búsqueda youtube_explode falló: $e");
    }

    // 3) yt-dlp, only on desktop (it is an external program).
    if (_isDesktop) {
      try {
        return await _searchViaYtDlp(q, limit: limit);
      } catch (e) {
        errors.add("yt-dlp: $e");
      }
    }
    throw Exception(errors.join(" · "));
  }

  Future<List<YoutubeAudioResult>> _searchViaInnertube(
    String q, {
    int limit = 12,
  }) async {
    final http.Response res = await http
        .post(
          Uri.parse(
            "https://www.youtube.com/youtubei/v1/search?prettyPrint=false",
          ),
          headers: const <String, String>{
            "content-type": "application/json; charset=utf-8",
            "user-agent":
                "Mozilla/5.0 (Windows NT 10.0; Win64; x64) "
                "AppleWebKit/537.36 (KHTML, like Gecko) "
                "Chrome/126.0.0.0 Safari/537.36",
            "accept-language": "es-ES,es;q=0.9,en;q=0.8",
            "origin": "https://www.youtube.com",
            "referer": "https://www.youtube.com/",
          },
          body: jsonEncode(<String, dynamic>{
            "context": <String, dynamic>{
              "client": <String, dynamic>{
                "clientName": "WEB",
                "clientVersion": "2.20250101.00.00",
                "hl": "es",
                "gl": "ES",
              },
            },
            "query": q,
            "params": "EgIQAQ%3D%3D",
          }),
        )
        .timeout(const Duration(seconds: 20));
    if (res.statusCode != 200) {
      throw Exception("HTTP ${res.statusCode}");
    }
    return parseInnertubeSearch(utf8.decode(res.bodyBytes), limit: limit);
  }

  /// Expands a playlist through the same Innertube endpoint the web client
  /// uses. Works on Android, where yt-dlp and the playlist HTML parser are not
  /// available/reliable.
  Future<List<YoutubeAudioResult>> _resolvePlaylistViaInnertube(
    String playlistId, {
    int limit = 12,
  }) async {
    final String browseId =
        playlistId.startsWith('VL') ? playlistId : 'VL$playlistId';
    final List<YoutubeAudioResult> out = <YoutubeAudioResult>[];
    final Set<String> seen = <String>{};
    String? continuation;
    for (int page = 0; page < 20 && out.length < limit; page++) {
      final Map<String, dynamic> body = <String, dynamic>{
        'context': const <String, dynamic>{
          'client': <String, dynamic>{
            'clientName': 'WEB',
            'clientVersion': '2.20250101.00.00',
            'hl': 'es',
            'gl': 'ES',
          },
        },
      };
      if (continuation == null) {
        body['browseId'] = browseId;
      } else {
        body['continuation'] = continuation;
      }
      final http.Response res = await http
          .post(
            Uri.parse(
              'https://www.youtube.com/youtubei/v1/browse?prettyPrint=false',
            ),
            headers: const <String, String>{
              'content-type': 'application/json; charset=utf-8',
              'user-agent':
                  'Mozilla/5.0 (Windows NT 10.0; Win64; x64) '
                  'AppleWebKit/537.36 (KHTML, like Gecko) '
                  'Chrome/126.0.0.0 Safari/537.36',
              'accept-language': 'es-ES,es;q=0.9,en;q=0.8',
              'origin': 'https://www.youtube.com',
              'referer': 'https://www.youtube.com/',
            },
            body: jsonEncode(body),
          )
          .timeout(const Duration(seconds: 20));
      if (res.statusCode != 200) {
        throw Exception('HTTP ${res.statusCode}');
      }
      final String text = utf8.decode(res.bodyBytes);
      for (final YoutubeAudioResult item
          in parseInnertubePlaylist(text, limit: limit)) {
        if (seen.add(item.id)) {
          out.add(item);
          if (out.length >= limit) break;
        }
      }
      final String? next = _playlistContinuationToken(jsonDecode(text));
      if (next == null || next == continuation) break;
      continuation = next;
    }
    return out.toList(growable: false);
  }

  String? _playlistContinuationToken(dynamic root) {
    String? token;
    void walk(dynamic n) {
      if (token != null) return;
      if (n is Map) {
        final dynamic cc = n['continuationCommand'];
        if (cc is Map && cc['token'] is String) {
          final String t = (cc['token'] as String).trim();
          if (t.isNotEmpty) {
            token = t;
            return;
          }
        }
        final dynamic ncd = n['nextContinuationData'];
        if (ncd is Map && ncd['continuation'] is String) {
          final String t = (ncd['continuation'] as String).trim();
          if (t.isNotEmpty) {
            token = t;
            return;
          }
        }
        for (final dynamic v in n.values) {
          walk(v);
          if (token != null) return;
        }
      } else if (n is List) {
        for (final dynamic v in n) {
          walk(v);
          if (token != null) return;
        }
      }
    }

    walk(root);
    return token;
  }

  Future<List<YoutubeAudioResult>> _searchViaYtDlp(
    String q, {
    int limit = 12,
  }) {
    return _ytdlpDump(<String>['ytsearch$limit:$q'], limit: limit);
  }

  /// Runs yt-dlp with `--dump-single-json` over [args] and maps the flat
  /// entries to results (shared by text search and pasted-URL resolution).
  Future<List<YoutubeAudioResult>> _ytdlpDump(
    List<String> args, {
    required int limit,
  }) async {
    final String ytdlp = await _resolveYtDlp();
    final ProcessResult r = await Process.run(ytdlp, <String>[
      '--dump-single-json',
      '--flat-playlist',
      '--skip-download',
      '--no-warnings',
      ...args,
    ]);
    if (r.exitCode != 0) {
      final String err = (r.stderr ?? '').toString().trim();
      throw Exception(err.isEmpty ? 'yt-dlp no pudo leer los resultados.' : err);
    }
    final String outText = (r.stdout ?? '').toString().trim();
    if (outText.isEmpty) return <YoutubeAudioResult>[];
    final dynamic decoded = jsonDecode(outText);
    final List<dynamic> entries = (decoded is Map && decoded['entries'] is List)
        ? (decoded['entries'] as List<dynamic>)
        : (decoded is List ? decoded : <dynamic>[]);
    final List<YoutubeAudioResult> out = <YoutubeAudioResult>[];
    for (final dynamic e in entries) {
      if (e is! Map) continue;
      final String id = (e['id'] ?? '').toString();
      if (id.isEmpty) continue;
      final String title = (e['title'] ?? 'Sin título').toString();
      final String author =
          (e['uploader'] ?? e['channel'] ?? e['artist'] ?? 'YouTube')
              .toString();
      final int seconds = ((e['duration'] ?? 0) as num).toInt();
      final String thumb = (e['thumbnail'] ?? '').toString().trim().isNotEmpty
          ? (e['thumbnail'] ?? '').toString()
          : 'https://i.ytimg.com/vi/$id/mqdefault.jpg';
      out.add(
        YoutubeAudioResult(
          id: id,
          title: title,
          author: author,
          duration: Duration(seconds: seconds < 0 ? 0 : seconds),
          thumbnailUrl: thumb,
          url: 'https://www.youtube.com/watch?v=$id',
        ),
      );
      if (out.length >= limit) break;
    }
    return out;
  }

  Future<DownloadedYoutubeAudio> downloadAudio({
    required YoutubeAudioResult item,
    required Directory tempDir,
    void Function(double progress)? onProgress,
  }) async {
    final List<String> errors = <String>[];
    // 1) Innertube player with the VisionOS client: signed audio URLs that are
    //    not ciphered and download at full speed (requires a Range header).
    try {
      return await _downloadViaInnertube(
        item: item,
        tempDir: tempDir,
        onProgress: onProgress,
      );
    } catch (e) {
      errors.add('Innertube: $e');
      debugPrint("[AuraMedia][YouTube] descarga Innertube falló: $e");
    }
    // 2) youtube_explode (pure Dart web page parsing)
    try {
      return await _downloadViaExplode(
        item: item,
        tempDir: tempDir,
        onProgress: onProgress,
      );
    } catch (e) {
      errors.add('youtube_explode: $e');
      debugPrint("[AuraMedia][YouTube] descarga youtube_explode falló: $e");
    }
    // 3) Fallback to yt-dlp (desktop only, it is an external program)
    if (_isDesktop) {
      try {
        return await _downloadViaYtDlp(
          item: item,
          tempDir: tempDir,
          onProgress: onProgress,
        );
      } catch (e) {
        errors.add('yt-dlp: $e');
      }
    }
    throw Exception(
      'No se pudo descargar el audio de este vídeo. '
      'Puede ser un directo o un vídeo con restricciones. '
      'Detalle: ${errors.join(" | ")}',
    );
  }

  /// Opens an anonymous YouTube session (cookies + visitor data) so the player
  /// API answers with playable formats instead of a bot check.
  Future<void> _ensureSession({bool force = false}) async {
    final DateTime? at = _sessionAt;
    if (!force &&
        _visitorData != null &&
        at != null &&
        DateTime.now().difference(at) < const Duration(minutes: 20)) {
      return;
    }
    final HttpClientRequest req = await _http
        .getUrl(Uri.parse('https://www.youtube.com/'))
        .timeout(const Duration(seconds: 20));
    req.headers.set('user-agent', _visionosUa);
    req.headers.set('accept-language', 'es-ES,es;q=0.9,en;q=0.8');
    final HttpClientResponse res = await req.close();
    final String body = await res.transform(utf8.decoder).join();
    _cookies.clear();
    for (final Cookie c in res.cookies) {
      _cookies[c.name] = c.value;
    }
    final String? vd =
        RegExp(r'"visitorData":"([^"]+)"').firstMatch(body)?.group(1);
    if (vd == null || vd.isEmpty) {
      throw Exception('YouTube no devolvió una sesión anónima.');
    }
    _visitorData = vd.replaceAll(r'\u003d', '=');
    _sessionAt = DateTime.now();
  }

  Future<Map<String, dynamic>> _innertubePlayerWith(
    String videoId,
    Map<String, dynamic> client, {
    String clientNameHeader = '1',
    String clientVersionHeader = '2.20240101',
  }) async {
    final HttpClientRequest req = await _http
        .postUrl(
          Uri.parse(
            'https://www.youtube.com/youtubei/v1/player?prettyPrint=false',
          ),
        )
        .timeout(const Duration(seconds: 20));
    req.headers.set('content-type', 'application/json');
    req.headers.set('x-youtube-client-name', clientNameHeader);
    req.headers.set('x-youtube-client-version', clientVersionHeader);
    req.headers.set('origin', 'https://www.youtube.com');
    req.headers.set('user-agent', (client['userAgent'] ?? _visionosUa).toString());
    final String? vd = _visitorData;
    if (vd != null) req.headers.set('x-goog-visitor-id', vd);
    if (_cookies.isNotEmpty) {
      req.headers.set(
        'cookie',
        _cookies.entries
            .map((MapEntry<String, String> e) => '${e.key}=${e.value}')
            .join('; '),
      );
    }
    req.write(
      jsonEncode(<String, dynamic>{
        'context': <String, dynamic>{
          'client': <String, dynamic>{
            'hl': 'es',
            'gl': 'ES',
            ...client,
          },
        },
        'videoId': videoId,
        'contentCheckOk': true,
        'racyCheckOk': true,
      }),
    );
    final HttpClientResponse res = await req.close();
    if (res.statusCode != 200) {
      await res.drain<void>();
      throw Exception('HTTP ${res.statusCode}');
    }
    final dynamic decoded = jsonDecode(await res.transform(utf8.decoder).join());
    if (decoded is! Map<String, dynamic>) {
      throw Exception('Respuesta del reproductor no válida.');
    }
    final String status = (decoded['playabilityStatus']?['status'] ?? '').toString();
    if (status != 'OK') {
      final String reason = (decoded['playabilityStatus']?['reason'] ?? status).toString();
      throw Exception(reason.isEmpty ? 'Vídeo no reproducible' : reason);
    }
    if (decoded['videoDetails']?['isLive'] == true) {
      throw Exception('No se pueden descargar directos en vivo.');
    }
    return decoded;
  }

  /// Picks the best progressive audio stream offered by the player response.
  _AudioStream _pickAudioStream(Map<String, dynamic> player) {
    final List<dynamic> formats = <dynamic>[
      ...((player['streamingData']?['adaptiveFormats'] as List?) ?? <dynamic>[]),
    ];
    final List<dynamic> audio = formats
        .where(
          (dynamic f) =>
              (f['mimeType'] ?? '').toString().startsWith('audio/') &&
              (f['url'] ?? '').toString().isNotEmpty,
        )
        .toList();
    if (audio.isEmpty) {
      throw Exception('El vídeo no ofrece pistas de audio descargables.');
    }
    int bitrateOf(dynamic f) => (f['bitrate'] as num?)?.toInt() ?? 0;
    final List<dynamic> mp4 = audio
        .where((dynamic f) => (f['mimeType'] ?? '').toString().contains('mp4'))
        .toList();
    final List<dynamic> pool = mp4.isNotEmpty ? mp4 : audio;
    pool.sort((dynamic a, dynamic b) => bitrateOf(b).compareTo(bitrateOf(a)));
    final dynamic best = pool.first;
    final String mime = (best['mimeType'] ?? '').toString();
    return _AudioStream(
      url: best['url'] as String,
      extension: mime.contains('webm') ? 'webm' : 'm4a',
      contentLength:
          int.tryParse((best['contentLength'] ?? '').toString()) ?? 0,
    );
  }

  Future<DownloadedYoutubeAudio> _downloadViaInnertube({
    required YoutubeAudioResult item,
    required Directory tempDir,
    void Function(double progress)? onProgress,
  }) async {
    await _ensureSession();
    final List<Map<String, Object>> clients = <Map<String, Object>>[
      <String, Object>{
        'name': '3', 'ver': '19.09.37',
        'client': <String, dynamic>{'clientName': 'ANDROID', 'clientVersion': '19.09.37', 'androidSdkVersion': 30, 'userAgent': _androidUa},
      },
      <String, Object>{
        'name': '5', 'ver': '19.09.3',
        'client': <String, dynamic>{'clientName': 'IOS', 'clientVersion': '19.09.3', 'deviceMake': 'Apple', 'deviceModel': 'iPhone16,2', 'userAgent': 'com.google.ios.youtube/19.09.3 (iPhone16,2; U; CPU iOS 17_4 like Mac OS X)', 'osName': 'iPhone', 'osVersion': '17.4.0.21E219'},
      },
      <String, Object>{
        'name': '2', 'ver': '2.20240101',
        'client': <String, dynamic>{'clientName': 'MWEB', 'clientVersion': '2.20240101', 'userAgent': _visionosUa},
      },
      <String, Object>{
        'name': '101', 'ver': '1.02',
        'client': <String, dynamic>{'clientName': 'VISIONOS', 'clientVersion': '1.02', 'deviceMake': 'Apple', 'deviceModel': 'RealityDevice17,1', 'userAgent': _visionosUa, 'osName': 'visionOS', 'osVersion': '26.5.23O471', 'utcOffsetMinutes': 0},
      },
    ];

    Object? lastErr;
    for (int attempt = 0; attempt < 2; attempt++) {
      if (attempt == 1) {
        try { await _ensureSession(force: true); } catch (_) {}
      }
      for (final Map<String, Object> c in clients) {
        try {
          final Map<String, dynamic> player = await _innertubePlayerWith(
            item.id,
            c['client'] as Map<String, dynamic>,
            clientNameHeader: c['name'] as String,
            clientVersionHeader: c['ver'] as String,
          );
          final _AudioStream stream = _pickAudioStream(player);
          final File outFile = File(
            p.join(
              tempDir.path,
              'yt_${item.id}_${DateTime.now().millisecondsSinceEpoch}'
              '.${stream.extension}',
            ),
          );
          final String ua = (c['client'] as Map<String, dynamic>)['userAgent']?.toString() ?? _visionosUa;
          final int total = stream.contentLength > 0
              ? stream.contentLength
              : await _probeSize(stream.url, userAgent: ua);
          final int received = await _downloadRanged(
            url: stream.url,
            target: outFile,
            total: total,
            userAgent: ua,
            onProgress: onProgress,
          );
          if (received == 0) {
            throw Exception('La descarga quedó vacía.');
          }
          final File? thumb = await _downloadThumb(item, tempDir);
          return DownloadedYoutubeAudio(sourceFile: outFile, coverFile: thumb);
        } catch (e) {
          lastErr = e;
          // limpia archivos parciales de este intento
          try {
            for (final FileSystemEntity f in tempDir.listSync()) {
              if (f is File && p.basename(f.path).startsWith('yt_${item.id}_') && !f.path.endsWith('.jpg') && !f.path.endsWith('.png') && !f.path.endsWith('.webp')) {
                f.deleteSync();
              }
            }
          } catch (_) {}
        }
      }
    }
    throw Exception(lastErr?.toString() ?? 'No se pudo obtener el audio.');
  }

  /// Reads the full size of a googlevideo resource with a one-byte probe.
  Future<int> _probeSize(String url, {String? userAgent}) async {
    try {
      final HttpClientRequest req = await _http
          .getUrl(Uri.parse(url))
          .timeout(const Duration(seconds: 20));
      req.headers.set('user-agent', userAgent ?? _visionosUa);
      req.headers.set('range', 'bytes=0-0');
      final HttpClientResponse res = await req.close();
      await res.drain<void>();
      final String? contentRange = res.headers.value('content-range');
      if (contentRange != null) {
        final int? size = int.tryParse(contentRange.split('/').last.trim());
        if (size != null && size > 0) return size;
      }
      return res.contentLength > 0 ? res.contentLength : 0;
    } catch (_) {
      return 0;
    }
  }

  /// Downloads [url] in explicit byte ranges. googlevideo refuses plain or
  /// open-ended requests for some videos, so each request asks for a concrete
  /// range. Progress is reported against [total].
  Future<int> _downloadRanged({
    required String url,
    required File target,
    required int total,
    String? userAgent,
    void Function(double progress)? onProgress,
  }) async {
    const int chunkSize = 8 * 1024 * 1024;
    final IOSink sink = target.openWrite();
    int start = 0;
    int received = 0;
    try {
      while (total <= 0 || start < total) {
        final int end = total > 0
            ? (start + chunkSize - 1 < total ? start + chunkSize - 1 : total - 1)
            : start + chunkSize - 1;
        int inChunk = 0;
        int status = 0;
        final HttpClientRequest req = await _http
            .getUrl(Uri.parse(url))
            .timeout(const Duration(seconds: 30));
        req.headers.set('user-agent', userAgent ?? _visionosUa);
        req.headers.set('accept', '*/*');
        req.headers.set('accept-language', 'es-ES,es;q=0.9,en;q=0.8');
        req.headers.set('range', 'bytes=$start-$end');
        final HttpClientResponse res = await req.close();
        status = res.statusCode;
        if (status != 200 && status != 206) {
          await res.drain<void>();
          throw Exception('HTTP $status');
        }
        await for (final List<int> chunk in res) {
          sink.add(chunk);
          inChunk += chunk.length;
          received += chunk.length;
          if (total > 0) {
            onProgress?.call((received / total).clamp(0.0, 1.0));
          }
        }
        start += inChunk;
        // Full-body responses (range ignored) or exhausted streams are done.
        if (inChunk == 0 || status == 200) break;
      }
    } finally {
      await sink.flush();
      await sink.close();
    }
    if (total > 0 && onProgress != null) onProgress(1.0);
    return received;
  }

  Future<DownloadedYoutubeAudio> _downloadViaExplode({
    required YoutubeAudioResult item,
    required Directory tempDir,
    void Function(double progress)? onProgress,
  }) async {
    final StreamManifest manifest = await _yt.videos.streamsClient.getManifest(
      item.id,
    );
    final List<AudioOnlyStreamInfo> audioOnly = manifest.audioOnly.toList();
    if (audioOnly.isEmpty) {
      throw Exception(
        'No se encontró un stream de audio disponible para este video.',
      );
    }
    AudioOnlyStreamInfo streamInfo = audioOnly.withHighestBitrate();
    final List<AudioOnlyStreamInfo> preferred = audioOnly.where((s) {
      final String c = s.container.name.toLowerCase();
      return c == 'mp4' || c == 'm4a';
    }).toList();
    if (preferred.isNotEmpty) {
      preferred.sort(
        (a, b) => b.bitrate.bitsPerSecond.compareTo(a.bitrate.bitsPerSecond),
      );
      streamInfo = preferred.first;
    }

    final String ext = streamInfo.container.name.toLowerCase() == 'webm'
        ? 'webm'
        : 'm4a';
    final File outFile = File(
      p.join(
        tempDir.path,
        'yt_${item.id}_${DateTime.now().millisecondsSinceEpoch}.$ext',
      ),
    );
    final IOSink sink = outFile.openWrite();
    final Stream<List<int>> stream = _yt.videos.streamsClient.get(streamInfo);
    final int total = streamInfo.size.totalBytes;
    int received = 0;
    await for (final List<int> data in stream) {
      sink.add(data);
      received += data.length;
      if (total > 0) {
        onProgress?.call((received / total).clamp(0.0, 1.0));
      }
    }
    await sink.close();

    final File? thumb = await _downloadThumb(item, tempDir);
    return DownloadedYoutubeAudio(sourceFile: outFile, coverFile: thumb);
  }

  Future<DownloadedYoutubeAudio> _downloadViaYtDlp({
    required YoutubeAudioResult item,
    required Directory tempDir,
    void Function(double progress)? onProgress,
  }) async {
    final String ytdlp = await _resolveYtDlp();
    final String outTpl = p.join(tempDir.path, 'yt_${item.id}.%(ext)s');
    final List<String> args = <String>[
      '--no-playlist',
      '--no-warnings',
      '--newline',
      '-f',
      'bestaudio/best',
      '-o',
      outTpl,
      item.url,
    ];
    final Process proc = await Process.start(ytdlp, args);
    final StringBuffer err = StringBuffer();
    proc.stderr.transform(utf8.decoder).listen((s) => err.write(s));
    final RegExp pctRe = RegExp(r'(\d+(?:\.\d+)?)%');
    String carry = '';
    await for (final String chunk in proc.stdout.transform(utf8.decoder)) {
      carry += chunk;
      final List<String> parts = carry.split(RegExp(r'[\r\n]+'));
      carry = parts.isEmpty ? '' : parts.removeLast();
      for (final String line in parts) {
        final RegExpMatch? m = pctRe.firstMatch(line);
        if (m != null) {
          final double pct = double.tryParse(m.group(1)!) ?? 0;
          onProgress?.call((pct / 100).clamp(0.0, 1.0));
        }
      }
    }
    final int code = await proc.exitCode;
    if (code != 0) {
      throw Exception('yt-dlp falló ($code): ${err.toString().trim()}');
    }
    final List<File> files = tempDir
        .listSync()
        .whereType<File>()
        .where(
          (f) =>
              p.basename(f.path).startsWith('yt_${item.id}.') &&
              !f.path.endsWith('.jpg') &&
              !f.path.endsWith('.png') &&
              !f.path.endsWith('.webp'),
        )
        .toList();
    if (files.isEmpty) {
      throw Exception('yt-dlp no generó archivo de audio.');
    }
    files.sort((a, b) => b.lengthSync().compareTo(a.lengthSync()));
    final File outFile = files.first;
    final File? thumb = await _downloadThumb(item, tempDir);
    return DownloadedYoutubeAudio(sourceFile: outFile, coverFile: thumb);
  }

  Future<String> _resolveYtDlp() async {
    const List<String> names = <String>['yt-dlp', 'yt-dlp.exe'];
    for (final String n in names) {
      try {
        final ProcessResult r = await Process.run(n, <String>['--version']);
        if (r.exitCode == 0) return n;
      } catch (_) {}
    }
    final String exeDir = p.dirname(Platform.resolvedExecutable);
    for (final String n in names) {
      final String local = p.join(exeDir, n);
      if (await File(local).exists()) return local;
    }
    // try to auto-download yt-dlp.exe on Windows
    if (Platform.isWindows) {
      final Directory dir = Directory(p.join(exeDir, 'tools'));
      if (!await dir.exists()) await dir.create(recursive: true);
      final File target = File(p.join(dir.path, 'yt-dlp.exe'));
      if (!await target.exists()) {
        final http.Client client = http.Client();
        try {
          final http.Request req = http.Request(
            'GET',
            Uri.parse(
              'https://github.com/yt-dlp/yt-dlp/releases/latest/download/yt-dlp.exe',
            ),
          );
          final http.StreamedResponse res = await client.send(req);
          if (res.statusCode >= 200 && res.statusCode < 300) {
            final IOSink sink = target.openWrite();
            await for (final List<int> chunk in res.stream) {
              sink.add(chunk);
            }
            await sink.close();
          } else {
            throw Exception('HTTP ${res.statusCode}');
          }
        } finally {
          client.close();
        }
      }
      if (await target.exists()) return target.path;
    }
    throw Exception(
      'No se encontró yt-dlp. Instala yt-dlp o coloca yt-dlp.exe junto a la app para habilitar descargas de YouTube.',
    );
  }

  Future<File?> _downloadThumb(
    YoutubeAudioResult item,
    Directory tempDir,
  ) async {
    try {
      final String thumbUrl = item.thumbnailUrl.trim();
      final Uri? thumbUri = Uri.tryParse(thumbUrl);
      if (thumbUri != null && thumbUri.hasScheme && thumbUri.hasAuthority) {
        final http.Response r = await http
            .get(thumbUri)
            .timeout(const Duration(seconds: 10));
        if (r.statusCode >= 200 &&
            r.statusCode < 300 &&
            r.bodyBytes.isNotEmpty) {
          final File thumb = File(
            p.join(tempDir.path, 'yt_${item.id}_cover.jpg'),
          );
          await thumb.writeAsBytes(r.bodyBytes);
          return thumb;
        }
      }
    } catch (_) {}
    // fallback: try default ytimg
    try {
      final Uri u = Uri.parse(
        'https://i.ytimg.com/vi/${item.id}/hqdefault.jpg',
      );
      final http.Response r = await http
          .get(u)
          .timeout(const Duration(seconds: 10));
      if (r.statusCode >= 200 && r.statusCode < 300 && r.bodyBytes.isNotEmpty) {
        final File thumb = File(
          p.join(tempDir.path, 'yt_${item.id}_cover.jpg'),
        );
        await thumb.writeAsBytes(r.bodyBytes);
        return thumb;
      }
    } catch (_) {}
    return null;
  }

  String _thumbUrl(Video v) {
    final List<String> candidates = <String>[
      v.thumbnails.mediumResUrl,
      v.thumbnails.highResUrl,
      v.thumbnails.lowResUrl,
      'https://i.ytimg.com/vi/${v.id.value}/mqdefault.jpg',
    ];
    for (final String c in candidates) {
      final String s = c.trim();
      final Uri? u = Uri.tryParse(s);
      if (u != null && u.hasScheme && u.hasAuthority) return s;
    }
    return 'https://i.ytimg.com/vi/${v.id.value}/mqdefault.jpg';
  }

  void dispose() {
    _yt.close();
    _http.close(force: true);
  }
}

class _AudioStream {
  const _AudioStream({
    required this.url,
    required this.extension,
    required this.contentLength,
  });

  final String url;
  final String extension;
  final int contentLength;
}

class DownloadedYoutubeAudio {
  const DownloadedYoutubeAudio({required this.sourceFile, this.coverFile});
  final File sourceFile;
  final File? coverFile;
}
