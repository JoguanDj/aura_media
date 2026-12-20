// Temporary: VISIONOS player with visitorData + cookies bootstrapped from web.
import 'dart:convert';
import 'dart:io';

Future<void> main(List<String> args) async {
  final String videoId = args.isNotEmpty ? args.first : 'Bd_YlSj5H98';
  const String ua =
      'Mozilla/5.0 (Macintosh; Intel Mac OS X 15_7_3) AppleWebKit/605.1.15 '
      '(KHTML, like Gecko) Version/26.0 Safari/605.1.15';

  final HttpClient c = HttpClient();
  // 1) bootstrap cookies + visitorData
  String visitorData = '';
  final Map<String, String> cookies = <String, String>{};
  final HttpClientRequest home = await c.getUrl(
    Uri.parse('https://www.youtube.com/'),
  );
  home.headers.set('user-agent', ua);
  home.headers.set('accept-language', 'es-ES,es;q=0.9');
  final HttpClientResponse homeRes = await home.close();
  final String homeBody = await homeRes.transform(utf8.decoder).join();
  for (final Cookie cookie in homeRes.cookies) {
    cookies[cookie.name] = cookie.value;
  }
  final RegExp vd = RegExp(r'"visitorData":"([^"]+)"');
  final RegExpMatch? m = vd.firstMatch(homeBody);
  if (m != null) visitorData = m.group(1)!.replaceAll(r'\u003d', '=');
  stdout.writeln(
    'home status=${homeRes.statusCode} bytes=${homeBody.length} '
    'cookies=${cookies.keys.join(",")} visitorData=${visitorData.isEmpty ? "-" : visitorData}',
  );

  // 2) player call
  final HttpClientRequest req = await c.postUrl(
    Uri.parse('https://www.youtube.com/youtubei/v1/player?prettyPrint=false'),
  );
  req.headers.set('content-type', 'application/json; charset=utf-8');
  req.headers.set('user-agent', ua);
  req.headers.set('origin', 'https://www.youtube.com');
  req.headers.set('x-youtube-client-name', '101');
  req.headers.set('x-youtube-client-version', '1.02');
  if (visitorData.isNotEmpty) {
    req.headers.set('x-goog-visitor-id', visitorData);
  }
  if (cookies.isNotEmpty) {
    req.headers.set(
      'cookie',
      cookies.entries.map((MapEntry<String, String> e) => '${e.key}=${e.value}').join('; '),
    );
  }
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
        if (visitorData.isNotEmpty) 'visitorData': visitorData,
      },
    },
    'videoId': videoId,
    'contentCheckOk': true,
    'racyCheckOk': true,
  }));
  final HttpClientResponse res = await req.close();
  final String text = await res.transform(utf8.decoder).join();
  stdout.writeln('player http=${res.statusCode} bytes=${text.length}');
  final dynamic j = jsonDecode(text);
  if (j is! Map) return;
  stdout.writeln(
    'status=${j['playabilityStatus']?['status']} '
    'reason=${j['playabilityStatus']?['reason']}',
  );
  final Map<String, dynamic> sd =
      (j['streamingData'] as Map?)?.cast<String, dynamic>() ??
      <String, dynamic>{};
  final List<dynamic> audio = <dynamic>[
    ...((sd['adaptiveFormats'] as List?) ?? <dynamic>[]),
  ].where((dynamic f) => f is Map && (f['mimeType'] ?? '').toString().startsWith('audio/')).toList();
  int plain = 0;
  int cipher = 0;
  for (final dynamic f in audio) {
    if ((f['url'] ?? '').toString().isNotEmpty) plain++;
    if ((f['signatureCipher'] ?? '').toString().isNotEmpty) cipher++;
  }
  stdout.writeln('audio=${audio.length} plain=$plain cipher=$cipher');
  for (final dynamic f in audio.take(4)) {
    final String u = (f['url'] ?? '').toString();
    stdout.writeln(
      ' itag=${f['itag']} ${f['mimeType']} bitrate=${f['bitrate']} '
      'len=${u.length} hasN=${u.contains('n=')}',
    );
    if (u.isNotEmpty) {
      final HttpClient h = HttpClient();
      final HttpClientRequest hr = await h.headUrl(Uri.parse(u));
      final HttpClientResponse hres = await hr.close();
      stdout.writeln(
        '   HEAD status=${hres.statusCode} len=${hres.headers.value('content-length')}',
      );
      h.close(force: true);
      break;
    }
  }
  c.close(force: true);
}
