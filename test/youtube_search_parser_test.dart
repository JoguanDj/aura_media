import 'dart:convert';

import 'package:aura_media/src/models/youtube_result.dart';
import 'package:aura_media/src/services/youtube_search_parser.dart';
import 'package:flutter_test/flutter_test.dart';

String _fixture() {
  final Map<String, dynamic> renderer1 = <String, dynamic>{
    'videoId': 'abc123',
    'title': <String, dynamic>{
      'runs': <Map<String, String>>[
        <String, String>{'text': 'Lofi '},
        <String, String>{'text': 'beats'},
      ],
    },
    'ownerText': <String, dynamic>{
      'runs': <Map<String, String>>[
        <String, String>{'text': 'Lofi Girl'},
      ],
    },
    'lengthText': <String, dynamic>{'simpleText': '1:02:03'},
    'thumbnail': <String, dynamic>{
      'thumbnails': <Map<String, dynamic>>[
        <String, dynamic>{
          'url': 'https://i.ytimg.com/vi/abc123/default.jpg',
          'width': 120,
        },
        <String, dynamic>{
          'url': 'https://i.ytimg.com/vi/abc123/mqdefault.jpg',
          'width': 320,
        },
        <String, dynamic>{
          'url': 'https://i.ytimg.com/vi/abc123/maxresdefault.jpg',
          'width': 1280,
        },
      ],
    },
  };
  final Map<String, dynamic> renderer2 = <String, dynamic>{
    'videoId': 'live42',
    'title': <String, dynamic>{'simpleText': 'Radio en directo'},
    'longBylineText': <String, dynamic>{
      'runs': <Map<String, String>>[
        <String, String>{'text': 'Canal Live'},
      ],
    },
    'thumbnail': <String, dynamic>{
      'thumbnails': <Map<String, dynamic>>[
        <String, dynamic>{
          'url': 'https://i.ytimg.com/vi/live42/mqdefault.jpg',
          'width': 320,
        },
      ],
    },
  };
  return jsonEncode(<String, dynamic>{
    'contents': <String, dynamic>{
      'twoColumnSearchResultsRenderer': <String, dynamic>{
        'primaryContents': <String, dynamic>{
          'sectionListRenderer': <String, dynamic>{
            'contents': <dynamic>[
              <String, dynamic>{
                'itemSectionRenderer': <String, dynamic>{
                  'contents': <dynamic>[
                    <String, dynamic>{'videoRenderer': renderer1},
                    <String, dynamic>{'videoRenderer': renderer2},
                    <String, dynamic>{'channelRenderer': <String, dynamic>{}},
                  ],
                },
              },
            ],
          },
        },
      },
    },
  });
}

void main() {
  group('parseYoutubeDurationLabel', () {
    test('parses minutes and seconds', () {
      expect(parseYoutubeDurationLabel('3:28'), const Duration(minutes: 3, seconds: 28));
    });

    test('parses hours', () {
      expect(parseYoutubeDurationLabel('1:02:03'), const Duration(hours: 1, minutes: 2, seconds: 3));
      expect(parseYoutubeDurationLabel('11:55:00'), const Duration(hours: 11, minutes: 55));
    });

    test('returns zero for live labels', () {
      expect(parseYoutubeDurationLabel(''), Duration.zero);
      expect(parseYoutubeDurationLabel('LIVE'), Duration.zero);
    });
  });

  group('parseInnertubeSearch', () {
    test('extracts video renderers and filters live streams', () {
      final List<YoutubeAudioResult> results = parseInnertubeSearch(_fixture());
      expect(results, hasLength(1));
      final YoutubeAudioResult r = results.single;
      expect(r.id, 'abc123');
      expect(r.title, 'Lofi beats');
      expect(r.author, 'Lofi Girl');
      expect(r.duration, const Duration(hours: 1, minutes: 2, seconds: 3));
      expect(r.url, 'https://www.youtube.com/watch?v=abc123');
      expect(r.thumbnailUrl, contains('mqdefault.jpg'));
    });

    test('respects the limit', () {
      expect(parseInnertubeSearch(_fixture(), limit: 0), isEmpty);
    });

    test('falls back to untimed results when everything is live', () {
      final String onlyLive = jsonEncode(<String, dynamic>{
        'a': <String, dynamic>{
          'videoRenderer': <String, dynamic>{
            'videoId': 'liveonly',
            'title': <String, dynamic>{'simpleText': 'Directo'},
            'lengthText': <String, dynamic>{'simpleText': 'EN DIRECTO'},
          },
        },
      });
      final List<YoutubeAudioResult> results = parseInnertubeSearch(onlyLive);
      expect(results, hasLength(1));
      expect(results.single.id, 'liveonly');
    });
  });
}
