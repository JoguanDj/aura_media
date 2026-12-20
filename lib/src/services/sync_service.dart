import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;

import 'library_service.dart';

/// Default LAN port used by the AuraMedia sync server.
const int syncDefaultPort = 8765;

/// Scope of a sync run: the whole downloads library or one device folder.
enum SyncScope { global, device }

/// One shared audio file. [path] is local-only and never sent over the wire.
class SyncFileItem {
  const SyncFileItem({
    required this.name,
    required this.size,
    required this.modifiedMs,
    this.path,
  });

  final String name;
  final int size;
  final int modifiedMs;
  final String? path;

  String get key => '$name|$size';

  Map<String, dynamic> toJson() => <String, dynamic>{
    'name': name,
    'size': size,
    'modifiedMs': modifiedMs,
  };

  static SyncFileItem fromJson(Map<String, dynamic> j) => SyncFileItem(
    name: (j['name'] ?? '') as String,
    size: (j['size'] ?? 0) as int,
    modifiedMs: (j['modifiedMs'] ?? 0) as int,
  );
}

/// A device explicitly approved by the user on the sync server.
class SyncTrustedDevice {
  const SyncTrustedDevice({
    required this.id,
    required this.name,
    required this.token,
    required this.approvedAtMs,
  });

  final String id;
  final String name;
  final String token;
  final int approvedAtMs;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    'name': name,
    'token': token,
    'approvedAtMs': approvedAtMs,
  };

  static SyncTrustedDevice fromJson(Map<String, dynamic> j) =>
      SyncTrustedDevice(
        id: (j['id'] ?? '') as String,
        name: (j['name'] ?? 'Dispositivo') as String,
        token: (j['token'] ?? '') as String,
        approvedAtMs: (j['approvedAtMs'] ?? 0) as int,
      );
}

/// Result returned by pairing/status calls.
class SyncPairResult {
  const SyncPairResult({
    required this.status,
    this.token,
    this.serverName,
  });

  final String status;
  final String? token;
  final String? serverName;
}

/// Basic server information shown before pairing.
class SyncProbe {
  const SyncProbe({required this.name, required this.deviceId});
  final String name;
  final String deviceId;
}

/// Files to send/receive and names that differ on both sides.
class SyncPlan {
  const SyncPlan({
    required this.toPull,
    required this.toPush,
    required this.conflicts,
  });
  final List<SyncFileItem> toPull;
  final List<SyncFileItem> toPush;
  final List<String> conflicts;

  int get totalFiles => toPull.length + toPush.length;
  int get totalBytes => <SyncFileItem>[...toPull, ...toPush].fold<int>(
    0,
    (int sum, SyncFileItem f) => sum + f.size,
  );
}

/// Rejects traversal, empty names and non-audio extensions.
String sanitizeSyncFileName(String raw) {
  final String s = raw.trim().replaceAll('\\', '/');
  if (s.isEmpty || s.contains('/') || s.contains('..')) return '';
  final String name = p.basename(s);
  if (name.isEmpty || name == '.' || name == '..') return '';
  final String ext = p.extension(name).toLowerCase().replaceFirst('.', '');
  if (!LibraryService.audioExts.contains(ext)) return '';
  return name;
}

/// Normalizes a user-entered LAN address (`192.168.1.5` -> full URL).
String normalizeSyncHost(String raw) {
  String s = raw.trim();
  if (s.isEmpty) return '';
  if (!s.contains('://')) s = 'http://$s';
  final Uri? uri = Uri.tryParse(s);
  if (uri == null || uri.host.isEmpty) return '';
  return Uri(
    scheme: uri.scheme,
    host: uri.host,
    port: uri.hasPort ? uri.port : syncDefaultPort,
  ).toString();
}

/// Computes what each side is missing. Same name + size is considered equal.
SyncPlan buildSyncPlan(
  List<SyncFileItem> local,
  List<SyncFileItem> remote,
) {
  final Map<String, SyncFileItem> l = <String, SyncFileItem>{
    for (final SyncFileItem f in local) f.key: f,
  };
  final Map<String, SyncFileItem> r = <String, SyncFileItem>{
    for (final SyncFileItem f in remote) f.key: f,
  };
  final List<SyncFileItem> toPull = <SyncFileItem>[];
  final List<SyncFileItem> toPush = <SyncFileItem>[];
  final List<String> conflicts = <String>[];

  for (final SyncFileItem f in remote) {
    if (l.containsKey(f.key)) continue;
    if (local.any((SyncFileItem x) => x.name == f.name)) {
      conflicts.add(f.name);
    } else {
      toPull.add(f);
    }
  }
  for (final SyncFileItem f in local) {
    if (r.containsKey(f.key)) continue;
    if (remote.any((SyncFileItem x) => x.name == f.name)) continue;
    toPush.add(f);
  }
  return SyncPlan(
    toPull: toPull,
    toPush: toPush,
    conflicts: conflicts..sort(),
  );
}

/// Parses the server manifest response (`{"items": [...]}`) and tolerates a
/// bare list for forward compatibility.
List<SyncFileItem> parseSyncManifest(String body) {
  final dynamic raw = jsonDecode(body);
  final dynamic list = raw is Map ? (raw['items'] ?? raw['files']) : raw;
  if (list is! List) {
    throw const FormatException('Manifiesto de sincronización inválido.');
  }
  return list
      .whereType<Map>()
      .map((Map e) => SyncFileItem.fromJson(e.cast<String, dynamic>()))
      .toList();
}

/// Local HTTP server. Runs on the PC (or any device that opts in) and only
/// accepts devices explicitly approved by the user through the UI.
class AuraSyncService {
  AuraSyncService({
    required this.getRootDir,
    required this.getDeviceDir,
    required this.deviceName,
    required this.onChanged,
    List<SyncTrustedDevice>? trusted,
    Random? random,
  })  : _random = random ?? Random.secure(),
        _trusted = <String, SyncTrustedDevice>{
          for (final SyncTrustedDevice d in trusted ?? const <SyncTrustedDevice>[])
            d.id: d,
        };

  final Future<String> Function() getRootDir;
  final Future<Directory> Function(String deviceId) getDeviceDir;
  final String deviceName;
  final void Function() onChanged;
  final Random _random;

  HttpServer? _server;
  String _lanAddress = '127.0.0.1';
  final Map<String, String> _pending = <String, String>{};
  final Set<String> _rejected = <String>{};
  final Map<String, SyncTrustedDevice> _trusted;

  bool get running => _server != null;
  int get port => _server?.port ?? 0;
  String code = '';
  List<SyncTrustedDevice> get trustedDevices =>
      _trusted.values.toList()..sort(
        (SyncTrustedDevice a, SyncTrustedDevice b) =>
            b.approvedAtMs.compareTo(a.approvedAtMs),
      );
  Map<String, String> get pendingDevices => Map<String, String>.from(_pending);

  Future<void> start() async {
    if (_server != null) return;
    final List<NetworkInterface> nics = await NetworkInterface.list(
      includeLoopback: false,
      type: InternetAddressType.IPv4,
    );
    for (final NetworkInterface nic in nics) {
      for (final InternetAddress addr in nic.addresses) {
        if (!addr.isLoopback) {
          _lanAddress = addr.address;
          break;
        }
      }
    }
    _server = await HttpServer.bind(InternetAddress.anyIPv4, 0);
    code = List<int>.generate(6, (_) => _random.nextInt(10)).join();
    _server!.listen(
      (HttpRequest req) => _handle(req),
      onError: (Object error) {},
    );
  }

  Future<void> stop() async {
    final HttpServer? s = _server;
    _server = null;
    code = '';
    if (s != null) await s.close(force: true);
  }

  String get lanAddress => _lanAddress;

  void approve(String deviceId) {
    final String? name = _pending.remove(deviceId);
    if (name == null) return;
    _rejected.remove(deviceId);
    _trusted[deviceId] = SyncTrustedDevice(
      id: deviceId,
      name: name,
      token: List<int>.generate(32, (_) => _random.nextInt(36))
          .map((int i) => 'abcdefghijklmnopqrstuvwxyz0123456789'[i])
          .join(),
      approvedAtMs: DateTime.now().millisecondsSinceEpoch,
    );
    onChanged();
  }

  void reject(String deviceId) {
    _pending.remove(deviceId);
    _rejected.add(deviceId);
    onChanged();
  }

  void revoke(String deviceId) {
    _trusted.remove(deviceId);
    _rejected.add(deviceId);
    onChanged();
  }

  Future<void> _handle(HttpRequest req) async {
    try {
      final String path = req.uri.path;
      if (path == '/ping') {
        _json(req, 200, <String, dynamic>{
          'name': deviceName,
          'deviceId': 'aura-server',
        });
        return;
      }
      if (path == '/pair' && req.method == 'POST') {
        await _pair(req);
        return;
      }
      if (path == '/status') {
        await _status(req);
        return;
      }
      final SyncTrustedDevice? d = _auth(req.uri);
      if (d == null) {
        _json(req, 403, <String, dynamic>{'error': 'Dispositivo no autorizado'});
        return;
      }
      if (path == '/manifest') {
        await _manifest(req, d.id);
      } else if (path == '/upload' && req.method == 'POST') {
        await _upload(req, d.id);
      } else if (path == '/file') {
        await _download(req, d.id);
      } else {
        _json(req, 404, <String, dynamic>{'error': 'Ruta no encontrada'});
      }
    } catch (e) {
      _json(req, 500, <String, dynamic>{'error': e.toString()});
    }
  }

  SyncTrustedDevice? _auth(Uri uri) {
    final String? token = uri.queryParameters['token'];
    if (token == null || token.isEmpty) return null;
    for (final SyncTrustedDevice d in _trusted.values) {
      if (d.token == token) return d;
    }
    return null;
  }

  Future<void> _pair(HttpRequest req) async {
    final Map<String, dynamic> body = await _readJson(req);
    final String code = (body['code'] ?? '') as String;
    final String id = (body['deviceId'] ?? '') as String;
    final String name = (body['deviceName'] ?? 'Dispositivo') as String;
    if (code != this.code || id.isEmpty) {
      _json(req, 403, <String, dynamic>{'error': 'Codigo incorrecto'});
      return;
    }
    final SyncTrustedDevice? ok = _trusted[id];
    if (ok != null) {
      _json(req, 200, <String, dynamic>{
        'status': 'approved',
        'token': ok.token,
        'serverName': deviceName,
      });
      return;
    }
    if (_rejected.contains(id)) {
      _json(req, 200, <String, dynamic>{'status': 'rejected'});
      return;
    }
    if (!_pending.containsKey(id)) {
      _pending[id] = name;
      onChanged();
    }
    _json(req, 200, <String, dynamic>{'status': 'pending'});
  }

  Future<void> _status(HttpRequest req) async {
    final String code = req.uri.queryParameters['code'] ?? '';
    final String id = req.uri.queryParameters['deviceId'] ?? '';
    // A previously approved device may reconnect with its saved token even
    // though the PC generated a new one-time code when the server restarted.
    final SyncTrustedDevice? tokenDevice = _auth(req.uri);
    final bool reconnect = tokenDevice != null && tokenDevice.id == id;
    if ((code != this.code && !reconnect) || id.isEmpty) {
      _json(req, 403, <String, dynamic>{'error': 'Codigo incorrecto'});
      return;
    }
    final SyncTrustedDevice? ok = _trusted[id];
    if (ok != null) {
      _json(req, 200, <String, dynamic>{
        'status': 'approved',
        'token': ok.token,
        'serverName': deviceName,
      });
      return;
    }
    if (_rejected.contains(id)) {
      _json(req, 200, <String, dynamic>{'status': 'rejected'});
      return;
    }
    _json(req, 200, <String, dynamic>{
      'status': _pending.containsKey(id) ? 'pending' : 'unknown',
    });
  }

  Future<void> _manifest(HttpRequest req, String deviceId) async {
    final SyncScope scope = _scope(req.uri);
    final List<SyncFileItem> items = await _manifestFor(scope, deviceId);
    _json(req, 200, <String, dynamic>{
      'items': items.map((SyncFileItem f) => f.toJson()).toList(),
    });
  }

  Future<void> _upload(HttpRequest req, String deviceId) async {
    final String? encoded = req.headers.value('x-aura-file');
    if (encoded == null || encoded.isEmpty) {
      _json(req, 400, <String, dynamic>{'error': 'Nombre de archivo ausente'});
      return;
    }
    final String name = sanitizeSyncFileName(
      utf8.decode(base64.decode(encoded)),
    );
    if (name.isEmpty) {
      _json(req, 400, <String, dynamic>{'error': 'Nombre de archivo no valido'});
      return;
    }
    final Directory dir = await _dirFor(_scope(req.uri), deviceId);
    if (!await dir.exists()) await dir.create(recursive: true);
    final File target = File(p.join(dir.path, name));
    final IOSink sink = target.openWrite();
    await for (final List<int> chunk in req) {
      sink.add(chunk);
    }
    await sink.close();
    _json(req, 200, <String, dynamic>{'ok': true});
  }

  Future<void> _download(HttpRequest req, String deviceId) async {
    final String name = sanitizeSyncFileName(
      req.uri.queryParameters['name'] ?? '',
    );
    if (name.isEmpty) {
      _json(req, 400, <String, dynamic>{'error': 'Nombre de archivo no valido'});
      return;
    }
    final Directory dir = await _dirFor(_scope(req.uri), deviceId);
    final File? file = await _findFile(dir, name);
    if (file == null) {
      _json(req, 404, <String, dynamic>{'error': 'Archivo no encontrado'});
      return;
    }
    req.response.headers.contentType = ContentType.binary;
    req.response.headers.contentLength = await file.length();
    await for (final List<int> chunk in file.openRead()) {
      req.response.add(chunk);
    }
    await req.response.close();
  }

  SyncScope _scope(Uri uri) =>
      uri.queryParameters['scope'] == 'device'
          ? SyncScope.device
          : SyncScope.global;

  Future<Directory> _dirFor(SyncScope scope, String deviceId) async {
    if (scope == SyncScope.device) return getDeviceDir(deviceId);
    return Directory(await getRootDir());
  }

  Future<List<SyncFileItem>> _manifestFor(
    SyncScope scope,
    String deviceId,
  ) async {
    final Directory dir = await _dirFor(scope, deviceId);
    if (!await dir.exists()) return <SyncFileItem>[];
    final List<SyncFileItem> out = <SyncFileItem>[];
    await for (final FileSystemEntity ent in dir.list(
      recursive: true,
      followLinks: false,
    )) {
      if (ent is! File) continue;
      final List<String> parts = p.split(ent.path);
      if (scope == SyncScope.global && parts.contains('Sync')) continue;
      final String name = sanitizeSyncFileName(p.basename(ent.path));
      if (name.isEmpty) continue;
      final FileStat st = await ent.stat();
      out.add(
        SyncFileItem(
          name: name,
          size: st.size,
          modifiedMs: st.modified.millisecondsSinceEpoch,
        ),
      );
    }
    out.sort((SyncFileItem a, SyncFileItem b) => a.name.compareTo(b.name));
    return out;
  }

  Future<File?> _findFile(Directory dir, String name) async {
    if (!await dir.exists()) return null;
    await for (final FileSystemEntity ent in dir.list(
      recursive: true,
      followLinks: false,
    )) {
      if (ent is File && p.basename(ent.path) == name) return ent;
    }
    return null;
  }

  Future<Map<String, dynamic>> _readJson(HttpRequest req) async {
    final String body = await utf8.decoder.bind(req).join();
    if (body.trim().isEmpty) return <String, dynamic>{};
    final dynamic j = jsonDecode(body);
    if (j is Map<String, dynamic>) return j;
    if (j is Map) return j.cast<String, dynamic>();
    return <String, dynamic>{};
  }

  void _json(HttpRequest req, int status, Map<String, dynamic> body) {
    req.response.statusCode = status;
    req.response.headers.contentType = ContentType.json;
    req.response.write(jsonEncode(body));
    req.response.close();
  }
}

/// HTTP client used by the mobile side to talk to the PC server.
class AuraSyncClient {
  const AuraSyncClient();

  Future<SyncProbe> probe(String host) async {
    final http.Response r = await http
        .get(Uri.parse('$host/ping'))
        .timeout(const Duration(seconds: 5));
    if (r.statusCode != 200) {
      throw Exception('No se pudo contactar con el servidor (${r.statusCode}).');
    }
    final Map<String, dynamic> j = _map(r.body);
    return SyncProbe(
      name: (j['name'] ?? 'AuraMedia') as String,
      deviceId: (j['deviceId'] ?? '') as String,
    );
  }

  Future<SyncPairResult> pair(
    String host, {
    required String code,
    required String deviceId,
    required String deviceName,
  }) async {
    final http.Response r = await http
        .post(
          Uri.parse('$host/pair'),
          headers: <String, String>{'content-type': 'application/json'},
          body: jsonEncode(<String, dynamic>{
            'code': code,
            'deviceId': deviceId,
            'deviceName': deviceName,
          }),
        )
        .timeout(const Duration(seconds: 8));
    return _result(r);
  }

  Future<SyncPairResult> status(
    String host, {
    required String code,
    required String deviceId,
    String token = '',
  }) async {
    final Map<String, String> query = <String, String>{
      'code': code,
      'deviceId': deviceId,
    };
    if (token.isNotEmpty) query['token'] = token;
    final Uri uri =
        Uri.parse('$host/status').replace(queryParameters: query);
    final http.Response r = await http
        .get(uri)
        .timeout(const Duration(seconds: 8));
    return _result(r);
  }

  Future<List<SyncFileItem>> manifest(
    String host, {
    required String token,
    required String deviceId,
    required SyncScope scope,
  }) async {
    final Uri uri = Uri.parse('$host/manifest').replace(
      queryParameters: <String, String>{
        'token': token,
        'deviceId': deviceId,
        'scope': scope.name,
      },
    );
    final http.Response r = await http
        .get(uri)
        .timeout(const Duration(seconds: 20));
    if (r.statusCode != 200) throw Exception(_error(r));
    return parseSyncManifest(r.body);
  }

  Future<void> upload(
    String host, {
    required String token,
    required String deviceId,
    required SyncScope scope,
    required SyncFileItem file,
  }) async {
    if (file.path == null) return;
    final Uri uri = Uri.parse('$host/upload').replace(
      queryParameters: <String, String>{
        'token': token,
        'deviceId': deviceId,
        'scope': scope.name,
      },
    );
    final List<int> bytes = await File(file.path!).readAsBytes();
    final http.Request req = http.Request('POST', uri);
    req.headers['x-aura-file'] = base64.encode(utf8.encode(file.name));
    req.bodyBytes = bytes;
    final http.StreamedResponse r = await http.Client().send(req).timeout(
      const Duration(seconds: 120),
    );
    if (r.statusCode != 200) throw Exception('No se pudo enviar ${file.name}.');
    await r.stream.drain<void>();
  }

  Future<void> download(
    String host, {
    required String token,
    required String deviceId,
    required SyncScope scope,
    required SyncFileItem file,
    required String destinationPath,
  }) async {
    final Uri uri = Uri.parse('$host/file').replace(
      queryParameters: <String, String>{
        'token': token,
        'deviceId': deviceId,
        'scope': scope.name,
        'name': file.name,
      },
    );
    final http.Request req = http.Request('GET', uri);
    final http.StreamedResponse r = await http.Client().send(req).timeout(
      const Duration(seconds: 120),
    );
    if (r.statusCode != 200) {
      throw Exception('No se pudo recibir ${file.name}.');
    }
    final File tmp = File('$destinationPath.part');
    final IOSink sink = tmp.openWrite();
    try {
      await for (final List<int> chunk in r.stream) {
        sink.add(chunk);
      }
      await sink.close();
      await tmp.rename(destinationPath);
    } catch (e) {
      try {
        await sink.close();
      } catch (_) {}
      if (await tmp.exists()) await tmp.delete();
      rethrow;
    }
  }

  SyncPairResult _result(http.Response r) {
    final Map<String, dynamic> j = _map(r.body);
    if (r.statusCode >= 400) {
      throw Exception((j['error'] ?? 'Error de sincronización').toString());
    }
    return SyncPairResult(
      status: (j['status'] ?? 'unknown') as String,
      token: j['token'] as String?,
      serverName: j['serverName'] as String?,
    );
  }

  Map<String, dynamic> _map(String body) {
    final dynamic j = jsonDecode(body);
    if (j is Map<String, dynamic>) return j;
    if (j is Map) return j.cast<String, dynamic>();
    return <String, dynamic>{};
  }

  String _error(http.Response r) {
    try {
      return (_map(r.body)['error'] ?? 'Error ${r.statusCode}').toString();
    } catch (_) {
      return 'Error ${r.statusCode}';
    }
  }
}
