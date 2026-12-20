import '../models/youtube_result.dart';

/// Devuelve la selección resultante de pulsar «Seleccionar todo».
///
/// Si todos los elementos visibles estaban seleccionados, los deselecciona;
/// en cualquier otro caso selecciona todos los visibles. La selección puede
/// contener elementos de búsquedas anteriores y se conserva.
Set<String> toggleYoutubeSelection(
  Set<String> current,
  List<YoutubeAudioResult> visible,
) {
  final Set<String> next = Set<String>.from(current);
  if (visible.isNotEmpty && visible.every((YoutubeAudioResult r) => next.contains(r.id))) {
    next.clear();
  } else {
    next.addAll(visible.map((YoutubeAudioResult r) => r.id));
  }
  return next;
}
