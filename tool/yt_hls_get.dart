// Temporary: dump hlsManifestUrl from VISIONOS player response.
import 'dart:convert';
import 'dart:io';

const String ua =
    'Mozilla/5.0 (Macintosh; Intel Mac OS X 15_7_3) AppleWebKit/605.1.15 '
    '(KHTML, like Gecko) Version/26.0 Safari/605.1.15';

Future<void> main(List<String> args) async {
  final String videoId = args.isNotEmpty ? args.first : 'Bd_YlSj5H98';
  final HttpClient c = HttpClient();
  final HttpClientRequest home =
      await c.getUrl(Uri.parse('https://www.youtube.com/'));
  home.headers.set('user-agent', ua);
  final HttpClientResponse homeRes = await home.close();
  final String homeBody = await homeRes.transform(utf8.decoder).join();
  final Map<String, String> cookies = <String, String>{
    for (final Cookie ck in homeRes.cookies) ck.name: ck.value,
  };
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
    cookies.entries.map((MapEntry<String, String> e) => '${e.key}=${e.value}').join('; '),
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
    'videoId': videoId,
    'contentCheckOk': true,
    'racyCheckOk': true,
    'playbackContext': <String, dynamic>{
      'contentPlaybackContext': <String, dynamic>{
        'html5Preference': 'HTML5_PREF_WANTS',
      },
    },
  }));
  final dynamic j = jsonDecode(
    await (await req.close()).transform(utf8.decoder).join(),
  );
  stdout.writeln('status=${j['playabilityStatus']?['status']}');
  stdout.writeln('hls=${j['streamingData']?['hlsManifestUrl']}');
  c.close(force: true);
}
