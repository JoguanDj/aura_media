// Temporary diagnostic: Innertube search from pure Dart.
import 'dart:convert';
import 'dart:io';

Future<void> main() async {
  final HttpClient c = HttpClient();
  final Map<String, dynamic> body = <String, dynamic>{
    'context': <String, dynamic>{
      'client': <String, dynamic>{
        'clientName': 'WEB',
        'clientVersion': '2.20250101.00.00',
        'hl': 'es',
        'gl': 'ES',
      },
    },
    'query': 'lofi',
    'params': 'EgIQAQ%3D%3D',
  };
  final HttpClientRequest req = await c.postUrl(
    Uri.parse('https://www.youtube.com/youtubei/v1/search?prettyPrint=false'),
  );
  req.headers.set('content-type', 'application/json');
  req.headers.set(
    'user-agent',
    'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0 Saxony/0.1',
  );
  req.headers.set('accept-language', 'es-ES,es;q=0.9');
  req.write(jsonEncode(body));
  final HttpClientResponse res = await req.close();
  final String text = await res.transform(utf8.decoder).join();
  stdout.writeln('status=${res.statusCode} bytes=${text.length}');
  final dynamic j = jsonDecode(text);
  final List<Map<String, dynamic>> vids = <Map<String, dynamic>>[];
  void walk(dynamic node) {
    if (node is Map) {
      if (node['videoRenderer'] is Map) {
        vids.add((node['videoRenderer'] as Map).cast<String, dynamic>());
      }
      for (final dynamic v in node.values) {
        walk(v);
      }
    } else if (node is List) {
      for (final dynamic v in node) {
        walk(v);
      }
    }
  }

  walk(j);
  stdout.writeln('videos=${vids.length}');
  for (final Map<String, dynamic> v in vids.take(5)) {
    final String id = (v['videoId'] ?? '').toString();
    final String title =
        ((v['title']?['runs'] as List?)?.map((dynamic r) => r['text']).join() ??
                '')
            .toString();
    final String author =
        ((v['ownerText']?['runs'] as List?)
                    ?.map((dynamic r) => r['text'])
                    .join() ??
                '')
            .toString();
    final String len = (v['lengthText']?['simpleText'] ?? '').toString();
    stdout.writeln(' - $id | $title | $author | $len');
  }
  c.close(force: true);
}
