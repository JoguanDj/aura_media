import 'package:aura_media/src/services/youtube_audio_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('YoutubeAudioService.looksLikeYoutubeUrl', () {
    test('reconoce enlaces watch, playlist, youtu.be y shorts', () {
      expect(
        YoutubeAudioService.looksLikeYoutubeUrl(
          'https://www.youtube.com/watch?v=abc123',
        ),
        isTrue,
      );
      expect(
        YoutubeAudioService.looksLikeYoutubeUrl(
          'https://youtube.com/playlist?list=PLfvBgYzp9y6QHkP3PmHkhe1YU1ppv_cxR&si=WH9-jMPepwTvEJyq',
        ),
        isTrue,
      );
      expect(
        YoutubeAudioService.looksLikeYoutubeUrl('https://youtu.be/abc123'),
        isTrue,
      );
      expect(
        YoutubeAudioService.looksLikeYoutubeUrl(
          'https://www.youtube.com/shorts/abc123',
        ),
        isTrue,
      );
    });

    test('descarta texto normal y enlaces no-YouTube', () {
      expect(YoutubeAudioService.looksLikeYoutubeUrl('bad bunny'), isFalse);
      expect(YoutubeAudioService.looksLikeYoutubeUrl(''), isFalse);
      expect(
        YoutubeAudioService.looksLikeYoutubeUrl('https://vimeo.com/12345'),
        isFalse,
      );
      expect(YoutubeAudioService.looksLikeYoutubeUrl('ftp://youtube.com/x'), isFalse);
    });
  });
}
