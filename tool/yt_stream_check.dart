// Temporary diagnostic: does youtube_explode stream solving work?
import 'dart:io';

import 'package:youtube_explode_dart/youtube_explode_dart.dart';

Future<void> main() async {
  final YoutubeExplode yt = YoutubeExplode();
  for (final String id in <String>['dQw4w9WgXcQ', 'jfKfPfyJRdk']) {
    try {
      final StreamManifest m = await yt.videos.streamsClient.getManifest(id);
      final List<AudioOnlyStreamInfo> audio = m.audioOnly.toList();
      stdout.writeln('$id audio streams=${audio.length}');
      for (final AudioOnlyStreamInfo a in audio.take(4)) {
        stdout.writeln(
          '   ${a.container.name} ${a.bitrate.kiloBitsPerSecond} kbps '
          '${(a.size.totalBytes / 1024 / 1024).toStringAsFixed(1)} MB '
          'url=${a.url.toString().substring(0, 60)}...',
        );
      }
    } catch (e) {
      stdout.writeln('$id FAILED: $e');
    }
  }
  yt.close();
}
