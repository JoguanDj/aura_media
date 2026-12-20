// Temporary: measure youtube_explode manifest + download speed.
// ignore_for_file: avoid_print

import 'dart:io';

import 'package:youtube_explode_dart/youtube_explode_dart.dart';

Future<void> main(List<String> args) async {
  final String id = args.isNotEmpty ? args.first : 'Bd_YlSj5H98';
  final YoutubeExplode yt = YoutubeExplode();
  final DateTime t0 = DateTime.now();
  final StreamManifest m = await yt.videos.streamsClient.getManifest(id);
  final List<AudioOnlyStreamInfo> audio = m.audioOnly.toList();
  print(
    'manifest in ${DateTime.now().difference(t0).inMilliseconds}ms '
    'audio=${audio.length}',
  );
  for (final AudioOnlyStreamInfo s in audio) {
    print('  itag=${s.tag} ${s.container.name} ${s.bitrate.kiloBitsPerSecond} '
        'hasN=${s.url.queryParameters.containsKey('n')} '
        'size=${s.size.totalBytes}');
  }
  if (audio.isEmpty) return;
  final AudioOnlyStreamInfo pick = audio.firstWhere(
    (AudioOnlyStreamInfo s) => s.container.name.toLowerCase() == 'mp4',
    orElse: () => audio.first,
  );
  final DateTime t1 = DateTime.now();
  int got = 0;
  await for (final List<int> chunk in yt.videos.streamsClient.get(pick)) {
    got += chunk.length;
  }
  final double secs = DateTime.now().difference(t1).inMilliseconds / 1000.0;
  print(
    'downloaded ${pick.tag} $got bytes in ${secs.toStringAsFixed(2)}s => '
    '${(got / 1024 / secs).toStringAsFixed(0)} KB/s',
  );
  yt.close();
  exit(0);
}
