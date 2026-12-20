// Temporary: VISIONOS player with signatureTimestamp in playbackContext.
import 'dart:convert';
import 'dart:io';

const String ua =
    'Mozilla/5.0 (Macintosh; Intel Mac OS X 15_7_3) AppleWebKit/605.1.15 '
    '(KHTML, like Gecko) Version/26.0 Safari/605.1.15';

final Map<String, String> _cookies = <String, String>{};

String _cookieHeader() =>
    _cookies.entries.map((MapEntry<String, String> e) => '${e.key}=${e.value}').join('; ');

void _storeCookies(HttpClientResponse res) {
  for (final Cookie c in res.cookies) {
    _cookies[c.name] = c.value;
  }
}

Future<String> _get(HttpClient c, String url, {String? accept}) async {
  final HttpClientRequest req = await c.getUrl(Uri.parse(url));
  req.headers.set('user-agent', ua);
  req.headers.set('accept-language', 'es-ES,es;q=0.9');
  if (_cookies.isNotEmpty) req.headers.set('cookie', _cookieHeader());
  if (accept != null) req.headers.set('accept', accept);
  final HttpClientResponse res = await req.close();
  _storeCookies(res);
  return res.transform(utf8.decoder).join();
}

Future<void> main() async {
  final String videoId = 'Bd_YlSj5H98';
  final HttpClient c = HttpClient();
  final String home = await _get(c, 'https://www.youtube.com/');
  String? vd = RegExp(r'"visitorData":"([^"]+)"').firstMatch(home)?.group(1);
  final String watch = await _get(
    c,
    'https://www.youtube.com/watch?v=$videoId&bpctr=9999999999&has_verified=1',
    accept: 'text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8',
  );
  vd ??= RegExp(r'"visitorData":"([^"]+)"').firstMatch(watch)?.group(1);
  vd = vd?.replaceAll(r'\u003d', '=');
  final String? jsPath =
      RegExp(r'"jsUrl":"([^"]+)"').firstMatch(watch)?.group(1) ??
      RegExp(r'/s/player/[A-Za-z0-9]+/player_ias[^"]*base\.js')
          .firstMatch(watch)
          ?.group(0);
  stdout.writeln('watch=${watch.length}b visitorData=${vd == null ? "-" : "ok"} js=$jsPath');
  String? sts;
  if (jsPath != null) {
    final String jsUrl = jsPath.startsWith('http')
        ? jsPath
        : 'https://www.youtube.com$jsPath';
    final String js = await _get(c, jsUrl);
    sts = RegExp(r'signatureTimestamp[:=](\d+)').firstMatch(js)?.group(1);
    stdout.writeln('playerJs=${js.length}b sts=$sts');
  }

  for (final bool withCtx in <bool>[false, true]) {
    final HttpClientRequest req = await c.postUrl(
      Uri.parse('https://www.youtube.com/youtubei/v1/player?prettyPrint=false'),
    );
    req.headers.set('content-type', 'application/json; charset=utf-8');
    req.headers.set('user-agent', ua);
    req.headers.set('origin', 'https://www.youtube.com');
    req.headers.set('x-youtube-client-name', '101');
    req.headers.set('x-youtube-client-version', '1.02');
    if (vd != null) req.headers.set('x-goog-visitor-id', vd);
    if (_cookies.isNotEmpty) req.headers.set('cookie', _cookieHeader());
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
          'visitorData': ?vd,
        },
      },
      'videoId': videoId,
      'contentCheckOk': true,
      'racyCheckOk': true,
      if (withCtx)
        'playbackContext': <String, dynamic>{
          'contentPlaybackContext': <String, dynamic>{
            if (sts != null) 'signatureTimestamp': int.tryParse(sts),
            'html5Preference': 'HTML5_PREF_WANTS',
          },
        },
    }));
    final HttpClientResponse res = await req.close();
    final dynamic j = jsonDecode(await res.transform(utf8.decoder).join());
    stdout.writeln(
      'withCtx=$withCtx status=${j['playabilityStatus']?['status']} '
      'reason=${j['playabilityStatus']?['reason']}',
    );
    final List<dynamic> audio = <dynamic>[
      ...((j['streamingData']?['adaptiveFormats'] as List?) ?? <dynamic>[]),
    ]
        .where((dynamic f) =>
            (f['mimeType'] ?? '').toString().startsWith('audio/'))
        .toList();
    for (final dynamic f in audio) {
      final String u = (f['url'] ?? '').toString();
      stdout.writeln(
        '  itag=${f['itag']} ${f['bitrate']} hasN=${u.contains('n=')} '
        'len=${u.length}',
      );
    }
  }
  c.close(force: true);
}

