import 'dart:convert';

import 'package:aura_media/src/services/youtube_search_parser.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> _lockup(String id, String title, String author, String dur) =>
    <String, dynamic>{
      'lockupViewModel': <String, dynamic>{
        'contentId': id,
        'contentType': 'LOCKUP_CONTENT_TYPE_VIDEO',
        'metadata': <String, dynamic>{
          'lockupMetadataViewModel': <String, dynamic>{
            'title': <String, dynamic>{'content': title},
            'metadata': <String, dynamic>{
              'contentMetadataViewModel': <String, dynamic>{
                'metadataRows': <dynamic>[
                  <String, dynamic>{
                    'metadataParts': <dynamic>[
                      <String, dynamic>{'text': <String, dynamic>{'content': author}},
                    ],
                  },
                ],
              },
            },
          },
        },
        'contentImage': <String, dynamic>{
          'thumbnailViewModel': <String, dynamic>{
            'image': <String, dynamic>{
              'sources': <dynamic>[
                <String, dynamic>{
                  'url': 'https://i.ytimg.com/vi/$id/hqdefault.jpg',
                  'width': 336,
                },
              ],
            },
            'overlays': <dynamic>[
              <String, dynamic>{
                'thumbnailBottomOverlayViewModel': <String, dynamic>{
                  'badges': <dynamic>[
                    <String, dynamic>{
                      'thumbnailBadgeViewModel': <String, dynamic>{'text': dur},
                    },
                  ],
                },
              },
            ],
          },
        },
      },
    };

Map<String, dynamic> _legacy(String id, String title, String author, String dur) =>
    <String, dynamic>{
      'playlistVideoRenderer': <String, dynamic>{
        'videoId': id,
        'title': <String, dynamic>{
          'runs': <dynamic>[<String, dynamic>{'text': title}],
        },
        'shortBylineText': <String, dynamic>{
          'runs': <dynamic>[<String, dynamic>{'text': author}],
        },
        'lengthText': <String, dynamic>{'simpleText': dur},
        'thumbnail': <String, dynamic>{
          'thumbnails': <dynamic>[
            <String, dynamic>{
              'url': 'https://i.ytimg.com/vi/$id/mqdefault.jpg',
              'width': 120,
            },
          ],
        },
      },
    };

void main() {
  test('parsea vídeos de playlist lockup y renderer antiguo', () {
    final Map<String, dynamic> response = <String, dynamic>{
      'contents': <String, dynamic>{
        'items': <dynamic>[
          _lockup('aaa111', 'Canción A', 'Artista A', '4:44'),
          _legacy('bbb222', 'Canción B', 'Artista B', '3:20'),
        ],
      },
    };

    final results =
        parseInnertubePlaylist(jsonEncode(response), limit: 10);

    expect(results.length, 2);
    expect(results[0].id, 'aaa111');
    expect(results[0].title, 'Canción A');
    expect(results[0].author, 'Artista A');
    expect(results[0].duration, const Duration(minutes: 4, seconds: 44));
    expect(results[0].url, 'https://www.youtube.com/watch?v=aaa111');
    expect(results[1].id, 'bbb222');
    expect(results[1].author, 'Artista B');
    expect(results[1].duration, const Duration(minutes: 3, seconds: 20));
  });

  test('respeta el límite de resultados de la playlist', () {
    final Map<String, dynamic> response = <String, dynamic>{
      'contents': <String, dynamic>{
        'items': <dynamic>[
          _lockup('aaa111', 'Canción A', 'Artista A', '4:44'),
          _legacy('bbb222', 'Canción B', 'Artista B', '3:20'),
        ],
      },
    };

    expect(parseInnertubePlaylist(jsonEncode(response), limit: 1).length, 1);
  });
}
