// Temporary Android diagnostic entry point: run the YouTube download path on a
// real device and print timings/progress to logcat.
// ignore_for_file: avoid_print

import "dart:io";

import "package:flutter/widgets.dart";

import "src/models/youtube_result.dart";
import "src/services/youtube_audio_service.dart";

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  print("[DIAG] start ${Platform.operatingSystem}");
  final YoutubeAudioResult item = YoutubeAudioResult(
    id: const String.fromEnvironment("DIAG_VIDEO", defaultValue: "Bd_YlSj5H98"),
    title: "Diag",
    author: "Diag",
    duration: const Duration(minutes: 3),
    thumbnailUrl: "https://i.ytimg.com/vi/Bd_YlSj5H98/hqdefault.jpg",
    url: "https://www.youtube.com/watch?v=Bd_YlSj5H98",
  );
  final Directory dir = await Directory.systemTemp.createTemp("diag_yt");
  final Stopwatch sw = Stopwatch()..start();
  int lastPct = -1;
  final YoutubeAudioService svc = YoutubeAudioService();
  try {
    final DownloadedYoutubeAudio dl = await svc.downloadAudio(
      item: item,
      tempDir: dir,
      onProgress: (double p) {
        final int pct = (p * 100).round();
        if (pct != lastPct) {
          lastPct = pct;
          print("[DIAG] progress=$pct% t=${sw.elapsedMilliseconds}ms");
        }
      },
    );
    final int size = await dl.sourceFile.length();
    print(
      "[DIAG] OK file=${dl.sourceFile.path} size=$size "
      "cover=${dl.coverFile?.path} total=${sw.elapsedMilliseconds}ms",
    );
  } catch (e, st) {
    print("[DIAG] FAIL after ${sw.elapsedMilliseconds}ms: $e\n$st");
  }
  svc.dispose();
  exit(0);
}

