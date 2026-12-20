/// Siguiente índice de la cola al avanzar o retroceder.
///
/// La cola se recorre en bucle: al llegar al final se vuelve al principio y
/// al retroceder desde la primera pista se salta a la última. Con una cola
/// vacía devuelve -1.
int stepQueueIndex(int current, int length, {bool forward = true}) {
  if (length <= 0) return -1;
  final int from = current < 0 ? 0 : current % length;
  if (forward) return (from + 1) % length;
  return (from - 1 + length) % length;
}
