// Temporary: measure throttling of VISIONOS audio URL (n param) in pure Dart.
import 'dart:convert';
import 'dart:io';

Future<void> main() async {
  const String ua =
      'Mozilla/5.0 (Macintosh; Intel Mac OS X 15_7_3) AppleWebKit/605.1.15 '
      '(KHTML, like Gecko) Version/26.0 Safari/605.1.15';
  final HttpClient c = HttpClient();
  String visitorData = '';
  final Map<String, String> cookies = <String, String>{};
  final HttpClientRequest home = await c.getUrl(
    Uri.parse('https://www.youtube.com/'),
  );
  home.headers.set('user-agent', ua);
  final HttpClientResponse homeRes = await home.close();
  final String homeBody = await homeRes.transform(utf8.decoder).join();
  for (final Cookie cookie in homeRes.cookies) {
    cookies[cookie.name] = cookie.value;
  }
  final RegExpMatch? m =
      RegExp(r'"visitorData":"([^"]+)"').firstMatch(homeBody);
  if (m != null) visitorData = m.group(1)!.replaceAll(r'\u003d', '=');

  final HttpClientRequest req = await c.postUrl(
    Uri.parse('https://www.youtube.com/youtubei/v1/player?prettyPrint=false'),
  );
  req.headers.set('content-type', 'application/json; charset=utf-8');
  req.headers.set('user-agent', ua);
  req.headers.set('x-youtube-client-name', '101');
  req.headers.set('x-youtube-client-version', '1.02');
  req.headers.set('x-goog-visitor-id', visitorData);
  req.headers.set('cookie', cookies.entries.map((e) => '${e.key}=${e.value}').join('; '));
  req.write(jsonEncode(<String, dynamic>{
    'context': <String, dynamic>{
      'client': <String, dynamic>{
        'clientName': 'VISIONOS',
        'clientVersion': '1.02',
        'deviceMake': 'Apple',
        'deviceModel': 'RealityDevice17,1',
        'userAgent': ua,
        'osName': 'visionOS',
        'osVersion': '26.5.23O471',
        'hl': 'es',
        'gl': 'ES',
        'visitorData': visitorData,
      },
    },
    'videoId': 'Bd_YlSj5H98',
    'contentCheckOk': true,
    'racyCheckOk': true,
  }));
  final HttpClientResponse res = await req.close();
  final dynamic j = jsonDecode(await res.transform(utf8.decoder).join());
  final List<dynamic> audio = <dynamic>[
    ...((j['streamingData']?['adaptiveFormats'] as List?) ?? <dynamic>[]),
  ].where((dynamic f) => (f['mimeType'] ?? '').toString().startsWith('audio/')).toList();
  for (final dynamic f in audio.where((dynamic f) => (f['mimeType'] ?? '').toString().contains('mp4')).toList()) {
    final Uri raw = Uri.parse(f['url'].toString()); final String u = raw.replace(queryParameters: Map<String,String>.from(raw.queryParameters)..remove('n')).toString();
    final HttpClient h = HttpClient();
    final DateTime t0 = DateTime.now();
    final HttpClientRequest hr = await h.getUrl(Uri.parse(u));
    hr.headers.set('user-agent', ua);
    final HttpClientResponse hr2 = await hr.close();
    final int total = hr2.contentLength;
    int got = 0;
    try {
      await for (final List<int> chunk in hr2.timeout(const Duration(seconds: 6))) {
        got += chunk.length;
        if (got > 2 * 1024 * 1024) break;
        if (DateTime.now().difference(t0).inSeconds >= 3) break;
      }
    } catch (_) {}
    final double secs = DateTime.now().difference(t0).inMilliseconds / 1000.0;
    stdout.writeln(
      'itag=${f['itag']} bitrate=${f['bitrate']} total=$total '
      'got=$got in ${secs.toStringAsFixed(2)}s => '
      '${(got / 1024 / (secs == 0 ? 1 : secs)).toStringAsFixed(0)} KB/s',
    );
    h.close(force: true);
  }
  c.close(force: true);
}

