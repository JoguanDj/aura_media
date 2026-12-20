// Temporary: measure VISIONOS 140 URL with and without Range header.
import 'dart:convert';
import 'dart:io';

const String ua =
    'Mozilla/5.0 (Macintosh; Intel Mac OS X 15_7_3) AppleWebKit/605.1.15 '
    '(KHTML, like Gecko) Version/26.0 Safari/605.1.15';

Future<String> visionosUrl(String videoId) async {
  final HttpClient c = HttpClient();
  final HttpClientRequest home =
      await c.getUrl(Uri.parse('https://www.youtube.com/'));
  home.headers.set('user-agent', ua);
  final HttpClientResponse homeRes = await home.close();
  final String body = await homeRes.transform(utf8.decoder).join();
  final String vd =
      RegExp(r'"visitorData":"([^"]+)"').firstMatch(body)!.group(1)!;
  final HttpClientRequest req = await c.postUrl(
    Uri.parse('https://www.youtube.com/youtubei/v1/player?prettyPrint=false'),
  );
  req.headers.set('content-type', 'application/json');
  req.headers.set('x-youtube-client-name', '101');
  req.headers.set('x-youtube-client-version', '1.02');
  req.headers.set('origin', 'https://www.youtube.com');
  req.headers.set('user-agent', ua);
  req.headers.set('x-goog-visitor-id', vd);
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
        'hl': 'en',
        'timeZone': 'UTC',
        'utcOffsetMinutes': 0,
      },
    },
    'videoId': videoId,
    'playbackContext': <String, dynamic>{
      'contentPlaybackContext': <String, dynamic>{
        'html5Preference': 'HTML5_PREF_WANTS',
      },
    },
    'contentCheckOk': true,
    'racyCheckOk': true,
  }));
  final dynamic j = jsonDecode(
    await (await req.close()).transform(utf8.decoder).join(),
  );
  c.close(force: true);
  for (final dynamic f
      in (j['streamingData']['adaptiveFormats'] as List<dynamic>)) {
    if ((f['itag'] ?? 0) == 140) return f['url'] as String;
  }
  throw StateError('no 140');
}

Future<void> measure(String url, {String? range, int cap = 1200 * 1024}) async {
  final HttpClient h = HttpClient();
  final Stopwatch sw = Stopwatch()..start();
  int got = 0;
  final HttpClientRequest req = await h.getUrl(Uri.parse(url));
  req.headers.set('user-agent', ua);
  if (range != null) req.headers.set('range', range);
  final HttpClientResponse res = await req.close();
  await for (final List<int> chunk in res) {
    got += chunk.length;
    if (cap > 0 && got >= cap) break;
    if (sw.elapsedMilliseconds > 20000) break;
  }
  final double secs = sw.elapsedMilliseconds / 1000.0;
  stdout.writeln(
    'range=${range ?? "-"} status=${res.statusCode} $got bytes in '
    '${secs.toStringAsFixed(2)}s => ${(got / 1024 / secs).toStringAsFixed(0)} KB/s',
  );
  h.close(force: true);
}

Future<void> main(List<String> args) async {
  final String url = await visionosUrl(args.isNotEmpty ? args.first : 'Bd_YlSj5H98');
  stdout.writeln('hasN=${Uri.parse(url).queryParameters.containsKey('n')}');
  stdout.writeln('query=${Uri.parse(url).queryParameters.keys.join(",")}');
  await measure(url);
  await measure(url, range: 'bytes=0-1048575');
  await measure(url, range: 'bytes=0-', cap: 0);
}

