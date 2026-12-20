// Temporary: dump raw Innertube player responses for debugging.
import 'dart:convert';
import 'dart:io';

const String videoId = 'Bd_YlSj5H98';

Future<void> probe(String label, Map<String, dynamic> context,
    Map<String, String> headers) async {
  final HttpClient c = HttpClient();
  try {
    final HttpClientRequest req = await c.postUrl(
      Uri.parse('https://www.youtube.com/youtubei/v1/player?prettyPrint=false'),
    );
    req.headers.set('content-type', 'application/json; charset=utf-8');
    headers.forEach(req.headers.set);
    req.write(jsonEncode(<String, dynamic>{
      'context': <String, dynamic>{'client': context},
      'videoId': videoId,
    }));
    final HttpClientResponse res = await req.close();
    final String body = await res.transform(utf8.decoder).join();
    stdout.writeln('=== $label status=${res.statusCode} bytes=${body.length}');
    stdout.writeln(body.length > 700 ? body.substring(0, 700) : body);
  } catch (e) {
    stdout.writeln('$label FAILED: $e');
  } finally {
    c.close(force: true);
  }
}

Future<void> main() async {
  const String androidUa =
      'com.google.android.youtube/19.44.38 (Linux; U; Android 11) gzip';
  await probe(
    'ANDROID',
    <String, dynamic>{
      'clientName': 'ANDROID',
      'clientVersion': '19.44.38',
      'androidSdkVersion': 30,
      'hl': 'es',
      'gl': 'ES',
    },
    <String, String>{
      'user-agent': androidUa,
      'x-youtube-client-name': '3',
      'x-youtube-client-version': '19.44.38',
      'origin': 'https://www.youtube.com',
    },
  );
  await probe(
    'TVHTML5_SIMPLY_EMBEDDED_PLAYER',
    <String, dynamic>{
      'clientName': 'TVHTML5_SIMPLY_EMBEDDED_PLAYER',
      'clientVersion': '2.0',
      'hl': 'es',
      'gl': 'ES',
    },
    <String, String>{
      'user-agent':
          'Mozilla/5.0 (ChromiumStylePlatform) Cobalt/Version.Build.Version',
      'origin': 'https://www.youtube.com',
    },
  );
  await probe(
    'WEB_EMBEDDED_PLAYER',
    <String, dynamic>{
      'clientName': 'WEB_EMBEDDED_PLAYER',
      'clientVersion': '1.20250101.00.00',
      'hl': 'es',
      'gl': 'ES',
    },
    <String, String>{
      'user-agent':
          'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36',
      'origin': 'https://www.youtube.com',
    },
  );
}
