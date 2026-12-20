import 'package:aura_media/src/models/youtube_result.dart';
import 'package:aura_media/src/utils/youtube_selection.dart';
import 'package:flutter_test/flutter_test.dart';

YoutubeAudioResult _result(String id) => YoutubeAudioResult(
      id: id,
      title: 'Título $id',
      author: 'Artista',
      duration: const Duration(minutes: 3),
      thumbnailUrl: 'https://i.ytimg.com/vi/$id/mqdefault.jpg',
      url: 'https://www.youtube.com/watch?v=$id',
    );

void main() {
  test('selecciona y deselecciona todos los visibles', () {
    final List<YoutubeAudioResult> visible = <YoutubeAudioResult>[
      _result('a'),
      _result('b'),
      _result('c'),
    ];

    final Set<String> all = toggleYoutubeSelection(<String>{}, visible);
    expect(all, <String>{'a', 'b', 'c'});

    final Set<String> none = toggleYoutubeSelection(all, visible);
    expect(none, isEmpty);
  });

  test('una selección parcial selecciona todo sin borrar otros ids', () {
    final List<YoutubeAudioResult> visible = <YoutubeAudioResult>[
      _result('a'),
      _result('b'),
    ];

    final Set<String> next =
        toggleYoutubeSelection(<String>{'a', 'other'}, visible);

    expect(next, <String>{'a', 'b', 'other'});
  });

  test('una lista vacía conserva la selección anterior', () {
    expect(
      toggleYoutubeSelection(<String>{'a'}, <YoutubeAudioResult>[]),
      <String>{'a'},
    );
  });
}
