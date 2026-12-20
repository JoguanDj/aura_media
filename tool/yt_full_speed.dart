// Temporary: full-file download timing with VISIONOS URL (itag 140/251).
import 'dart:convert';
import 'dart:io';

const String ua =
    'Mozilla/5.0 (Macintosh; Intel Mac OS X 15_7_3) AppleWebKit/605.1.15 '
    '(KHTML, like Gecko) Version/26.0 Safari/605.1.15';

final Map<String, String> _cookies = <String, String>{};

Future<void> main() async {
  final HttpClient c = HttpClient();
  final HttpClientRequest home =
      await c.getUrl(Uri.parse('https://www.youtube.com/'));
  home.headers.set('user-agent', ua);
  final HttpClientResponse homeRes = await home.close();
  final String homeBody = await homeRes.transform(utf8.decoder).join();
  for (final Cookie ck in homeRes.cookies) {
    _cookies[ck.name] = ck.value;
  }
  final String vd =
      RegExp(r'"visitorData":"([^"]+)"').firstMatch(homeBody)!.group(1)!;
  final HttpClientRequest req = await c.postUrl(
    Uri.parse('https://www.youtube.com/youtubei/v1/player?prettyPrint=false'),
  );
  req.headers.set('content-type', 'application/json; charset=utf-8');
  req.headers.set('user-agent', ua);
  req.headers.set('origin', 'https://www.youtube.com');
  req.headers.set('x-youtube-client-name', '101');
  req.headers.set('x-youtube-client-version', '1.02');
  req.headers.set('x-goog-visitor-id', vd);
  req.headers.set(
    'cookie',
    _cookies.entries.map((MapEntry<String, String> e) => '${e.key}=${e.value}').join('; '),
  );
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
        'visitorData': vd,
      },
    },
    'videoId': 'Bd_YlSj5H98',
    'contentCheckOk': true,
    'racyCheckOk': true,
  }));
  final dynamic j = jsonDecode(
    await (await req.close()).transform(utf8.decoder).join(),
  );
  final List<dynamic> audio = <dynamic>[
    ...((j['streamingData']?['adaptiveFormats'] as List?) ?? <dynamic>[]),
  ].where((dynamic f) => (f['mimeType'] ?? '').toString().startsWith('audio/')).toList();
  final dynamic f = audio.firstWhere(
    (dynamic f) => (f['mimeType'] ?? '').toString().contains('mp4'),
    orElse: () => audio.first,
  );
  final String url = f['url'].toString();
  stdout.writeln('itag=${f['itag']} clen=${f['contentLength']}');
  final HttpClient h = HttpClient();
  final DateTime t0 = DateTime.now();
  final HttpClientRequest hr = await h.getUrl(Uri.parse(url));
  hr.headers.set('user-agent', ua);
  final HttpClientResponse res = await hr.close();
  int got = 0;
  await for (final List<int> chunk in res) {
    got += chunk.length;
  }
  final double secs = DateTime.now().difference(t0).inMilliseconds / 1000.0;
  stdout.writeln(
    'status=${res.statusCode} got=$got in ${secs.toStringAsFixed(2)}s => '
    '${(got / 1024 / secs).toStringAsFixed(0)} KB/s',
  );
  h.close(force: true);
  c.close(force: true);
}
