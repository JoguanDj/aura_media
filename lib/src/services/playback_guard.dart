import 'dart:io';

import 'package:path/path.dart' as p;

import '../models/media_models.dart';

/// Normaliza una ruta local para poder compararla sin importar mayúsculas
/// ni separadores redundantes.
String normalizePlaybackPath(String path) {
  final String normalized = p.normalize(path.trim());
  return Platform.isWindows || Platform.isMacOS
      ? normalized.toLowerCase()
      : normalized;
}

/// Convierte una ruta guardada en absoluta usando [fallbackDir] como base.
String absoluteMediaPath(String path, String fallbackDir) {
  final String trimmed = path.trim();
  if (trimmed.isEmpty) return '';
  if (p.isAbsolute(trimmed)) return p.normalize(trimmed);
  final String base = fallbackDir.trim().isEmpty
      ? Directory.current.path
      : fallbackDir.trim();
  return p.normalize(p.join(base, trimmed));
}

/// Como [absoluteMediaPath], pero prefiere una ruta que exista realmente.
String resolveExistingMediaPath(String path, String fallbackDir) {
  final String resolved = absoluteMediaPath(path, fallbackDir);
  if (File(resolved).existsSync() || p.isAbsolute(path)) return resolved;
  final String fromCwd =
      p.normalize(p.join(Directory.current.path, path.trim()));
  if (File(fromCwd).existsSync()) return fromCwd;
  return resolved;
}

/// Volumen de un paso del fundido entre pistas.
/// [step] 0 = volumen completo, [steps] = silencio.
double fadeVolume(double target, int step, int steps) {
  if (steps <= 0) return target;
  final int s = step.clamp(0, steps).toInt();
  return (target * (1 - s / steps)).clamp(0, 100).toDouble();
}

/// Volumen que debe aplicarse al reproductor (0 cuando está silenciado).
double effectiveVolume({required bool muted, required double volume}) =>
    muted ? 0 : volume.clamp(0, 100);

/// Indica si una descarga o conversión sigue escribiendo en [path].
///
/// Un archivo parcial existe en disco, pero no se puede reproducir: hay que
/// esperar a que el trabajo termine y cierre el archivo.
bool isPathBeingWritten(List<MediaJob> jobs, String path) {
  final String target = normalizePlaybackPath(path);
  if (target.isEmpty) return false;
  return jobs.any((MediaJob job) {
    final String? output = job.outputPath;
    if (output == null) return false;
    final bool active = job.state == JobState.queued ||
        job.state == JobState.running;
    return active && normalizePlaybackPath(output) == target;
  });
}
