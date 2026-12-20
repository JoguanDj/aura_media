class YoutubeAudioResult {
  const YoutubeAudioResult({
    required this.id,
    required this.title,
    required this.author,
    required this.duration,
    required this.thumbnailUrl,
    required this.url,
  });

  final String id;
  final String title;
  final String author;
  final Duration duration;
  final String thumbnailUrl;
  final String url;

  String get durationLabel {
    final int m = duration.inMinutes;
    final int s = duration.inSeconds % 60;
    return '$m:${s.toString().padLeft(2, '0')}';
  }
}
