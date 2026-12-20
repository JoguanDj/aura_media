import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:ffmpeg_kit_flutter_new_audio/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new_audio/ffmpeg_session.dart';
import 'package:ffmpeg_kit_flutter_new_audio/return_code.dart';
import 'package:path/path.dart' as p;

/// Result of one FFmpeg execution.
class FfmpegResult {
  const FfmpegResult({required this.exitCode, required this.output});

  final int exitCode;
  final String output;

  bool get ok => exitCode == 0;

  /// Last meaningful line of the FFmpeg output, useful for error messages.
  String get lastLine {
    final List<String> lines = const LineSplitter()
        .convert(output)
        .map((String l) => l.trim())
        .where((String l) => l.isNotEmpty)
        .toList();
    return lines.isEmpty ? 'FFmpeg no devolvió información.' : lines.last;
  }
}

/// A running FFmpeg execution that can be cancelled.
class FfmpegTask {
  const FfmpegTask({this.sessionId, this.process, required this.result});

  final int? sessionId;
  final Process? process;
  final Future<FfmpegResult> result;

  Future<void> cancel() async {
    try {
      process?.kill();
    } catch (_) {}
    final int? id = sessionId;
    if (id != null) {
      try {
        await FFmpegKit.cancel(id);
      } catch (_) {}
    }
  }
}

/// Runs FFmpeg on every platform.
///
/// On Android/iOS the FFmpeg binaries are bundled with the app
/// (ffmpeg_kit_flutter_new_audio), so no external installation is required.
/// On desktop the system `ffmpeg` executable is used when available.
class FfmpegService {
  static bool get usesBundled => Platform.isAndroid || Platform.isIOS;

  /// Starts an FFmpeg execution and returns immediately with a task handle.
  Future<FfmpegTask> start(List<String> args) async {
    if (usesBundled) {
      final Completer<FfmpegResult> completer = Completer<FfmpegResult>();
      final FFmpegSession session = await FFmpegKit.executeWithArgumentsAsync(
        args,
        (FFmpegSession s) {
          unawaited(_completeBundledSession(s, completer));
        },
      );
      return FfmpegTask(
        sessionId: session.getSessionId(),
        result: completer.future,
      );
    }

    final String path = await desktopPath();
    final Process process = await Process.start(path, args);
    final StringBuffer output = StringBuffer();
    final Future<void> stderrDone = process.stderr
        .transform(utf8.decoder)
        .forEach(output.write);
    // Drain stdout so the child process never blocks on a full pipe.
    unawaited(process.stdout.drain<void>());
    final Future<FfmpegResult> result = () async {
      final int code = await process.exitCode;
      await stderrDone;
      return FfmpegResult(exitCode: code, output: output.toString());
    }();
    return FfmpegTask(process: process, result: result);
  }

  Future<void> _completeBundledSession(
    FFmpegSession session,
    Completer<FfmpegResult> completer,
  ) async {
    try {
      final ReturnCode? returnCode = await session.getReturnCode();
      final String logs =
          (await session.getAllLogsAsString()) ??
          (await session.getOutput()) ??
          '';
      final int exitCode = ReturnCode.isSuccess(returnCode)
          ? 0
          : (ReturnCode.isCancel(returnCode) ? -1 : 1);
      if (!completer.isCompleted) {
        completer.complete(FfmpegResult(exitCode: exitCode, output: logs));
      }
    } catch (e, stack) {
      if (!completer.isCompleted) completer.completeError(e, stack);
    }
  }

  /// Locates the desktop FFmpeg executable.
  Future<String> desktopPath() async {
    const List<String> names = <String>['ffmpeg', 'ffmpeg.exe'];
    for (final String name in names) {
      try {
        final ProcessResult r = await Process.run(name, <String>['-version']);
        if (r.exitCode == 0) return name;
      } catch (_) {}
    }
    final String exeDir = p.dirname(Platform.resolvedExecutable);
    for (final String name in names) {
      final String local = p.join(exeDir, name);
      if (await File(local).exists()) return local;
    }
    throw Exception(
      'No se encontró ffmpeg. Instálalo o coloca ffmpeg.exe junto a la app.',
    );
  }
}
