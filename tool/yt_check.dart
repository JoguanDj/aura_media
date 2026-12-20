// Temporary end-to-end check: Innertube search -> parser.
import 'dart:convert';
import 'dart:io';

import 'package:aura_media/src/models/youtube_result.dart';
import 'package:aura_media/src/services/youtube_search_parser.dart';

Future<void> main() async {
  final HttpClient c = HttpClient();
  final HttpClientRequest req = await c.postUrl(
    Uri.parse('https://www.youtube.com/youtubei/v1/search?prettyPrint=false'),
  );
  req.headers.set('content-type', 'application/json; charset=utf-8');
  req.headers.set(
    'user-agent',
    'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
    '(KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36',
  );
  req.headers.set('accept-language', 'es-ES,es;q=0.9,en;q=0.8');
  req.headers.set('origin', 'https://www.youtube.com');
  req.headers.set('referer', 'https://www.youtube.com/');
  req.write(
    jsonEncode(<String, dynamic>{
      'context': <String, dynamic>{
        'client': <String, dynamic>{
          'clientName': 'WEB',
          'clientVersion': '2.20250101.00.00',
          'hl': 'es',
          'gl': 'ES',
        },
      },
      'query': 'malú',
      'params': 'EgIQAQ%3D%3D',
    }),
  );
  final HttpClientResponse res = await req.close();
  final String body = await res.transform(utf8.decoder).join();
  stdout.writeln('status=${res.statusCode} bytes=${body.length}');
  final List<YoutubeAudioResult> results = parseInnertubeSearch(body, limit: 12);
  stdout.writeln('results=${results.length}');
  for (final YoutubeAudioResult r in results.take(6)) {
    stdout.writeln(
      ' - ${r.id} | ${r.title} | ${r.author} | ${r.durationLabel} | '
      '${r.thumbnailUrl}',
    );
  }
  c.close(force: true);
}
