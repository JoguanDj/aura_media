import 'package:aura_media/src/models/media_models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Track json roundtrip', () {
    const track = Track(
      id: 't1',
      title: 'Cancion',
      artist: 'Artista',
      album: 'Album',
      duration: Duration(seconds: 90),
      format: 'MP3',
      kind: MediaKind.music,
      mood: 'calma',
      localPath: 'C:/music/a.mp3',
      isFavorite: true,
      addedAtMs: 123,
    );
    final Track back = Track.fromJson(track.toJson());
    expect(back.id, 't1');
    expect(back.title, 'Cancion');
    expect(back.duration.inSeconds, 90);
    expect(back.isFavorite, true);
    expect(back.localPath, 'C:/music/a.mp3');
  });

  test('MediaJob json roundtrip', () {
    const job = MediaJob(
      id: 'j1',
      title: 'Demo',
      subtitle: 'sub',
      type: JobType.download,
      state: JobState.running,
      progress: 0.4,
      formatFrom: 'WEB',
      formatTo: 'MP3',
      source: 'https://example.com/a.mp3',
      outputPath: 'C:/d/a.mp3',
    );
    final MediaJob back = MediaJob.fromJson(job.toJson());
    expect(back.type, JobType.download);
    expect(back.state, JobState.running);
    expect(back.progress, closeTo(0.4, 0.001));
    expect(back.source, 'https://example.com/a.mp3');
  });
}
