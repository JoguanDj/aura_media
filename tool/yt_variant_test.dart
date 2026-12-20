// Temporary: compare VISIONOS player request variants for 'n' throttling.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

const String uaYtDlp =
    'Mozilla/5.0 (Macintosh; Intel Mac OS X 15_7_3) AppleWebKit/605.1.15 '
    '(KHTML, like Gecko) Version/26.0 Safari/605.1.15';

const String videoId = 'Bd_YlSj5H98';

class _Session {
  final HttpClient client = HttpClient();
  final Map<String, String> cookies = <String, String>{};
  String? visitorData;

  String get cookieHeader => cookies.entries
      .map((MapEntry<String, String> e) => '${e.key}=${e.value}')
      .join('; ');

  Future<String> get(String url, {String? accept}) async {
    final HttpClientRequest req = await client.getUrl(Uri.parse(url));
    req.headers.set('user-agent', uaYtDlp);
    req.headers.set('accept-language', 'es-ES,es;q=0.9');
    if (cookies.isNotEmpty) req.headers.set('cookie', cookieHeader);
    if (accept != null) req.headers.set('accept', accept);
    final HttpClientResponse res = await req.close();
    for (final Cookie c in res.cookies) {
      cookies[c.name] = c.value;
    }
    return res.transform(utf8.decoder).join();
  }

  Future<Map<String, dynamic>> player({
    required bool visitorInBody,
    required bool sendCookies,
    required String hl,
    required bool sendGl,
    required bool playbackContext,
  }) async {
    final String home = await get('https://www.youtube.com/');
    final String? vd =
        RegExp(r'"visitorData":"([^"]+)"').firstMatch(home)?.group(1);
    visitorData = vd?.replaceAll(r'\u003d', '=');
    final HttpClientRequest req = await client.postUrl(
      Uri.parse('https://www.youtube.com/youtubei/v1/player?prettyPrint=false'),
    );
    req.headers.set('content-type', 'application/json');
    req.headers.set('x-youtube-client-name', '101');
    req.headers.set('x-youtube-client-version', '1.02');
    req.headers.set('origin', 'https://www.youtube.com');
    req.headers.set('user-agent', uaYtDlp);
    if (visitorData != null) {
      req.headers.set('x-goog-visitor-id', visitorData!);
    }
    if (sendCookies && cookies.isNotEmpty) {
      req.headers.set('cookie', cookieHeader);
    }
    req.write(jsonEncode(<String, dynamic>{
      'context': <String, dynamic>{
        'client': <String, dynamic>{
          'clientName': 'VISIONOS',
          'clientVersion': '1.02',
          'deviceMake': 'Apple',
          'deviceModel': 'RealityDevice17,1',
          'userAgent': uaYtDlp,
          'osName': 'visionOS',
          'osVersion': '26.5.23O471',
          'hl': hl,
          if (sendGl) 'gl': 'ES',
          'timeZone': 'UTC',
          'utcOffsetMinutes': 0,
          if (visitorInBody && visitorData != null) 'visitorData': visitorData,
        },
      },
      'videoId': videoId,
      if (playbackContext)
        'playbackContext': <String, dynamic>{
          'contentPlaybackContext': <String, dynamic>{
            'html5Preference': 'HTML5_PREF_WANTS',
          },
        },
      'contentCheckOk': true,
      'racyCheckOk': true,
    }));
    final HttpClientResponse res = await req.close();
    return jsonDecode(
          await res.transform(utf8.decoder).join(),
        )
        as Map<String, dynamic>;
  }

  void close() => client.close(force: true);
}

Future<void> measure(String label, String url) async {
  final HttpClient h = HttpClient();
  h.connectionTimeout = const Duration(seconds: 10);
  final Stopwatch sw = Stopwatch()..start();
  int got = 0;
  try {
    final HttpClientRequest req = await h.getUrl(Uri.parse(url));
    req.headers.set('user-agent', uaYtDlp);
    final HttpClientResponse res = await req.close();
    if (res.statusCode != 200 && res.statusCode != 206) {
      stdout.writeln('  $label: HEAD status=${res.statusCode}');
      h.close(force: true);
      return;
    }
    await for (final List<int> chunk in res) {
      got += chunk.length;
      if (got >= 400 * 1024) break;
      if (sw.elapsedMilliseconds > 15000) break;
    }
    final double secs = sw.elapsedMilliseconds / 1000.0;
    stdout.writeln(
      '  $label: $got bytes in ${secs.toStringAsFixed(2)}s => '
      '${secs > 0 ? (got / 1024 / secs).toStringAsFixed(0) : "?"} KB/s',
    );
  } catch (e) {
    stdout.writeln('  $label: error $e after $got bytes');
  }
  h.close(force: true);
}

Future<void> main() async {
  final Map<String, Map<String, dynamic>> variants = <String, Map<String, dynamic>>{
    'A yt-dlp exact': <String, dynamic>{
      'visitorInBody': false,
      'sendCookies': false,
      'hl': 'en',
      'sendGl': false,
      'playbackContext': true,
    },
    'B +cookies': <String, dynamic>{
      'visitorInBody': false,
      'sendCookies': true,
      'hl': 'en',
      'sendGl': false,
      'playbackContext': true,
    },
    'C +visitorBody': <String, dynamic>{
      'visitorInBody': true,
      'sendCookies': false,
      'hl': 'en',
      'sendGl': false,
      'playbackContext': true,
    },
    'D current(es/gl/cookie/body)': <String, dynamic>{
      'visitorInBody': true,
      'sendCookies': true,
      'hl': 'es',
      'sendGl': true,
      'playbackContext': true,
    },
    'E hl=es only': <String, dynamic>{
      'visitorInBody': false,
      'sendCookies': false,
      'hl': 'es',
      'sendGl': false,
      'playbackContext': true,
    },
    'F +gl=ES': <String, dynamic>{
      'visitorInBody': false,
      'sendCookies': false,
      'hl': 'en',
      'sendGl': true,
      'playbackContext': true,
    },
  };

  for (final MapEntry<String, Map<String, dynamic>> entry in variants.entries) {
    final _Session s = _Session();
    try {
      final Map<String, dynamic> j = await s.player(
        visitorInBody: entry.value['visitorInBody'] as bool,
        sendCookies: entry.value['sendCookies'] as bool,
        hl: entry.value['hl'] as String,
        sendGl: entry.value['sendGl'] as bool,
        playbackContext: entry.value['playbackContext'] as bool,
      );
      final dynamic status = j['playabilityStatus']?['status'];
      final List<dynamic> formats = <dynamic>[
        ...((j['streamingData']?['adaptiveFormats'] as List?) ?? <dynamic>[]),
      ];
      dynamic pick;
      for (final dynamic f in formats) {
        if ((f['itag'] ?? 0) == 140) pick = f;
      }
      pick ??= formats.firstWhere(
        (dynamic f) =>
            (f['mimeType'] ?? '').toString().startsWith('audio/'),
        orElse: () => null,
      );
      final String url = (pick?['url'] ?? '').toString();
      final bool hasN = Uri.tryParse(url)?.queryParameters.containsKey('n') ?? false;
      stdout.writeln(
        '${entry.key}: status=$status itag=${pick?['itag']} hasN=$hasN '
        'audio=${formats.where((dynamic f) => "${f['mimeType']}".startsWith('audio/')).length}',
      );
      if (url.isNotEmpty) {
        await measure(entry.key, url);
      }
    } catch (e) {
      stdout.writeln('${entry.key}: FAILED $e');
    }
    s.close();
  }
}
