// Temporary: probe Innertube player clients for plain (non-ciphered) audio URLs.
import 'dart:convert';
import 'dart:io';

const String videoId = 'Bd_YlSj5H98';

class Probe {
  const Probe(this.label, this.body, this.headers);
  final String label;
  final Map<String, dynamic> body;
  final Map<String, String> headers;
}

Future<void> run(Probe probe) async {
  final HttpClient c = HttpClient();
  try {
    final HttpClientRequest req = await c.postUrl(
      Uri.parse('https://www.youtube.com/youtubei/v1/player?prettyPrint=false'),
    );
    req.headers.set('content-type', 'application/json; charset=utf-8');
    probe.headers.forEach(req.headers.set);
    req.write(jsonEncode(<String, dynamic>{
      'context': <String, dynamic>{'client': probe.body},
      'videoId': videoId,
      'contentCheckOk': true,
      'racyCheckOk': true,
    }));
    final HttpClientResponse res = await req.close();
    final String text = await res.transform(utf8.decoder).join();
    dynamic j;
    try {
      j = jsonDecode(text);
    } catch (_) {
      stdout.writeln('${probe.label}: status=${res.statusCode} non-json ${text.length}b');
      return;
    }
    if (j is! Map) {
      stdout.writeln('${probe.label}: status=${res.statusCode} unexpected');
      return;
    }
    final dynamic ps = j['playabilityStatus'];
    final List<dynamic> formats =
        (j['streamingData']?['adaptiveFormats'] as List?) ?? <dynamic>[];
    final List<dynamic> audio = formats
        .where((dynamic f) =>
            (f['mimeType'] ?? '').toString().startsWith('audio/'))
        .toList();
    final int plain = audio
        .where((dynamic f) => (f['url'] ?? '').toString().isNotEmpty)
        .length;
    final int cipher = audio
        .where((dynamic f) => (f['signatureCipher'] ?? '').toString().isNotEmpty)
        .length;
    stdout.writeln(
      '${probe.label}: http=${res.statusCode} status=${j['playabilityStatus']?['status']} '
      'reason=${ps?['reason']} audio=${audio.length} plain=$plain cipher=$cipher',
    );
    if (plain > 0) {
      final dynamic f = audio.firstWhere(
        (dynamic f) => (f['url'] ?? '').toString().isNotEmpty,
      );
      final String u = f['url'].toString();
      stdout.writeln('  itag=${f['itag']} ${f['mimeType']}');
      stdout.writeln('  url=${u.substring(0, u.length > 110 ? 110 : u.length)}');
      stdout.writeln('  hasN=${u.contains('&n=') || u.contains('?n=')}');
    }
  } catch (e) {
    stdout.writeln('${probe.label} FAILED: $e');
  } finally {
    c.close(force: true);
  }
}

Future<void> main() async {
  final List<Probe> probes = <Probe>[
    Probe(
      'ANDROID',
      <String, dynamic>{
        'clientName': 'ANDROID',
        'clientVersion': '19.44.38',
        'androidSdkVersion': 30,
        'osName': 'Android',
        'osVersion': '11',
        'hl': 'es',
        'gl': 'ES',
      },
      <String, String>{
        'user-agent':
            'com.google.android.youtube/19.44.38 (Linux; U; Android 11) gzip',
        'x-youtube-client-name': '3',
        'x-youtube-client-version': '19.44.38',
      },
    ),
    Probe(
      'ANDROID_VR',
      <String, dynamic>{
        'clientName': 'ANDROID_VR',
        'clientVersion': '1.60.19',
        'deviceMake': 'Oculus',
        'deviceModel': 'Quest 3',
        'androidSdkVersion': 32,
        'osName': 'Android',
        'osVersion': '12L',
        'hl': 'es',
        'gl': 'ES',
      },
      <String, String>{
        'user-agent':
            'com.google.android.apps.youtube.vr.oculus/1.60.19 (Linux; U; Android 12L; eureka-user Build/SQ3A.220605.009.A1) gzip',
        'x-youtube-client-name': '28',
        'x-youtube-client-version': '1.60.19',
      },
    ),
    Probe(
      'TVHTML5',
      <String, dynamic>{
        'clientName': 'TVHTML5',
        'clientVersion': '7.20250101.18.00',
        'hl': 'es',
        'gl': 'ES',
      },
      <String, String>{
        'user-agent':
            'Mozilla/5.0 (SMART-TV; Linux; Tizen 6.0) AppleWebKit/537.36 (KHTML, like Gecko) 76.0.3809.146/6.0 TV Safari/537.36',
        'x-youtube-client-name': '7',
        'x-youtube-client-version': '7.20250101.18.00',
      },
    ),
    Probe(
      'IOS',
      <String, dynamic>{
        'clientName': 'IOS',
        'clientVersion': '19.45.4',
        'deviceMake': 'Apple',
        'deviceModel': 'iPhone16,2',
        'osName': 'iPhone',
        'osVersion': '18.1.0.22B83',
        'hl': 'es',
        'gl': 'ES',
      },
      <String, String>{
        'user-agent':
            'com.google.ios.youtube/19.45.4 (iPhone16,2; U; CPU iOS 18_1_0 like Mac OS X;)',
        'x-youtube-client-name': '5',
        'x-youtube-client-version': '19.45.4',
      },
    ),
    Probe(
      'MWEB',
      <String, dynamic>{
        'clientName': 'MWEB',
        'clientVersion': '2.20250101.00.00',
        'hl': 'es',
        'gl': 'ES',
      },
      <String, String>{
        'user-agent':
            'Mozilla/5.0 (Linux; Android 14; Pixel 8) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.6478.71 Mobile Safari/537.36',
        'x-youtube-client-name': '2',
        'x-youtube-client-version': '2.20250101.00.00',
      },
    ),
  ];
  for (final Probe p in probes) {
    await run(p);
  }
}
