enum MediaKind { music, podcast, recording }

enum JobState { queued, running, done, failed, canceled }

enum JobType { download, convert }

class Track {
  const Track({
    required this.id,
    required this.title,
    required this.artist,
    required this.album,
    required this.duration,
    required this.format,
    required this.kind,
    this.mood = '',
    this.localPath,
    this.isFavorite = false,
    this.artworkPath,
    this.lyrics,
    this.addedAtMs = 0,
  });

  final String id;
  final String title;
  final String artist;
  final String album;
  final Duration duration;
  final String format; // mp3, m4a, wav, flac...
  final MediaKind kind;
  final String mood;
  final String? localPath;
  final bool isFavorite;
  final String? artworkPath;
  final String? lyrics;
  final int addedAtMs;

  String get durationLabel {
    final int m = duration.inMinutes;
    final int s = duration.inSeconds % 60;
    return '$m:${s.toString().padLeft(2, '0')}';
  }

  Track copyWith({
    String? title,
    String? artist,
    String? album,
    Duration? duration,
    String? format,
    MediaKind? kind,
    String? mood,
    String? localPath,
    bool? isFavorite,
    String? artworkPath,
    String? lyrics,
    int? addedAtMs,
  }) {
    return Track(
      id: id,
      title: title ?? this.title,
      artist: artist ?? this.artist,
      album: album ?? this.album,
      duration: duration ?? this.duration,
      format: format ?? this.format,
      kind: kind ?? this.kind,
      mood: mood ?? this.mood,
      localPath: localPath ?? this.localPath,
      isFavorite: isFavorite ?? this.isFavorite,
      artworkPath: artworkPath ?? this.artworkPath,
      lyrics: lyrics ?? this.lyrics,
      addedAtMs: addedAtMs ?? this.addedAtMs,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    'title': title,
    'artist': artist,
    'album': album,
    'durationMs': duration.inMilliseconds,
    'format': format,
    'kind': kind.name,
    'mood': mood,
    'localPath': localPath,
    'isFavorite': isFavorite,
    'artworkPath': artworkPath,
    'lyrics': lyrics,
    'addedAtMs': addedAtMs,
  };

  static Track fromJson(Map<String, dynamic> j) {
    return Track(
      id: (j['id'] ?? '') as String,
      title: (j['title'] ?? 'Sin titulo') as String,
      artist: (j['artist'] ?? 'Desconocido') as String,
      album: (j['album'] ?? 'Biblioteca local') as String,
      duration: Duration(milliseconds: (j['durationMs'] ?? 0) as int),
      format: ((j['format'] ?? 'AUDIO') as String).toUpperCase(),
      kind: MediaKind.values.firstWhere(
        (MediaKind k) => k.name == j['kind'],
        orElse: () => MediaKind.music,
      ),
      mood: (j['mood'] ?? '') as String,
      localPath: j['localPath'] as String?,
      isFavorite: (j['isFavorite'] ?? false) as bool,
      artworkPath: j['artworkPath'] as String?,
      lyrics: j['lyrics'] as String?,
      addedAtMs: (j['addedAtMs'] ?? 0) as int,
    );
  }
}

class MediaJob {
  const MediaJob({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.type,
    required this.state,
    required this.progress,
    required this.formatFrom,
    required this.formatTo,
    this.outputPath,
    this.source,
    this.error,
    this.createdAtMs = 0,
  });

  final String id;
  final String title;
  final String subtitle;
  final JobType type;
  final JobState state;
  final double progress; // 0..1
  final String formatFrom;
  final String formatTo;
  final String? outputPath;
  final String? source;
  final String? error;
  final int createdAtMs;

  String get typeLabel => type == JobType.download ? 'Descarga' : 'Conversión';
  String get stateLabel {
    switch (state) {
      case JobState.queued:
        return 'En cola';
      case JobState.running:
        return 'En curso';
      case JobState.done:
        return 'Listo';
      case JobState.failed:
        return 'Error';
      case JobState.canceled:
        return 'Cancelado';
    }
  }

  MediaJob copyWith({
    String? title,
    String? subtitle,
    JobType? type,
    JobState? state,
    double? progress,
    String? formatFrom,
    String? formatTo,
    String? outputPath,
    String? source,
    String? error,
    int? createdAtMs,
  }) {
    return MediaJob(
      id: id,
      title: title ?? this.title,
      subtitle: subtitle ?? this.subtitle,
      type: type ?? this.type,
      state: state ?? this.state,
      progress: progress ?? this.progress,
      formatFrom: formatFrom ?? this.formatFrom,
      formatTo: formatTo ?? this.formatTo,
      outputPath: outputPath ?? this.outputPath,
      source: source ?? this.source,
      error: error ?? this.error,
      createdAtMs: createdAtMs ?? this.createdAtMs,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    'title': title,
    'subtitle': subtitle,
    'type': type.name,
    'state': state.name,
    'progress': progress,
    'formatFrom': formatFrom,
    'formatTo': formatTo,
    'outputPath': outputPath,
    'source': source,
    'error': error,
    'createdAtMs': createdAtMs,
  };

  static MediaJob fromJson(Map<String, dynamic> j) {
    return MediaJob(
      id: (j['id'] ?? '') as String,
      title: (j['title'] ?? '') as String,
      subtitle: (j['subtitle'] ?? '') as String,
      type: JobType.values.firstWhere(
        (JobType t) => t.name == j['type'],
        orElse: () => JobType.download,
      ),
      state: JobState.values.firstWhere(
        (JobState s) => s.name == j['state'],
        orElse: () => JobState.queued,
      ),
      progress: ((j['progress'] ?? 0.0) as num).toDouble(),
      formatFrom: (j['formatFrom'] ?? '') as String,
      formatTo: (j['formatTo'] ?? '') as String,
      outputPath: j['outputPath'] as String?,
      source: j['source'] as String?,
      error: j['error'] as String?,
      createdAtMs: (j['createdAtMs'] ?? 0) as int,
    );
  }
}

class PlaylistCard {
  const PlaylistCard({
    required this.id,
    required this.name,
    required this.count,
    required this.accentIndex,
    required this.description,
    this.trackIds = const <String>[],
  });
  final String id;
  final String name;
  final int count;
  final int accentIndex;
  final String description;
  final List<String> trackIds;

  PlaylistCard copyWith({
    String? name,
    int? count,
    int? accentIndex,
    String? description,
    List<String>? trackIds,
  }) {
    return PlaylistCard(
      id: id,
      name: name ?? this.name,
      count: count ?? this.count,
      accentIndex: accentIndex ?? this.accentIndex,
      description: description ?? this.description,
      trackIds: trackIds ?? this.trackIds,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    'name': name,
    'count': count,
    'accentIndex': accentIndex,
    'description': description,
    'trackIds': trackIds,
  };

  static PlaylistCard fromJson(Map<String, dynamic> j) => PlaylistCard(
    id: (j['id'] ?? '') as String,
    name: (j['name'] ?? 'Lista') as String,
    count: (j['count'] ?? 0) as int,
    accentIndex: (j['accentIndex'] ?? 0) as int,
    description: (j['description'] ?? '') as String,
    trackIds: ((j['trackIds'] as List<dynamic>?) ?? const <dynamic>[])
        .cast<String>(),
  );
}

class LyricLine {
  const LyricLine(this.time, this.text);
  final Duration time;
  final String text;
}

class QueueEntry {
  const QueueEntry({required this.trackId});
  final String trackId;
  Map<String, dynamic> toJson() => <String, dynamic>{'trackId': trackId};
  static QueueEntry fromJson(Map<String, dynamic> j) => QueueEntry(trackId: (j['trackId'] ?? '') as String);
}

class RecentEntry {
  const RecentEntry({required this.trackId, required this.playedAtMs, this.positionMs = 0});
  final String trackId;
  final int playedAtMs;
  final int positionMs;
  Map<String, dynamic> toJson() => <String, dynamic>{'trackId': trackId, 'playedAtMs': playedAtMs, 'positionMs': positionMs};
  static RecentEntry fromJson(Map<String, dynamic> j) => RecentEntry(
    trackId: (j['trackId'] ?? '') as String,
    playedAtMs: (j['playedAtMs'] ?? 0) as int,
    positionMs: (j['positionMs'] ?? 0) as int,
  );
}
