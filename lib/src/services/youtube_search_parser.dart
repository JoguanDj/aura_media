import 'dart:convert';

import '../models/youtube_result.dart';

/// Parses the JSON returned by YouTube's Innertube `search` endpoint.
///
/// Pure function (no I/O) so it can be unit tested without network access.
/// Returns up to [limit] playable videos. Live streams (without a fixed
/// duration) are filtered out when there are regular videos available.
List<YoutubeAudioResult> parseInnertubeSearch(
  String jsonText, {
  int limit = 12,
}) {
  final dynamic root = jsonDecode(jsonText);
  final List<YoutubeAudioResult> timed = <YoutubeAudioResult>[];
  final List<YoutubeAudioResult> untimed = <YoutubeAudioResult>[];
  final Set<String> seen = <String>{};

  void walk(dynamic node) {
    if (node is Map) {
      final dynamic renderer = node['videoRenderer'];
      if (renderer is Map) {
        final YoutubeAudioResult? item = parseVideoRenderer(renderer);
        if (item != null && seen.add(item.id)) {
          if (item.duration > Duration.zero) {
            timed.add(item);
          } else {
            untimed.add(item);
          }
        }
      }
      for (final dynamic value in node.values) {
        walk(value);
      }
    } else if (node is List) {
      for (final dynamic value in node) {
        walk(value);
      }
    }
  }

  walk(root);
  final List<YoutubeAudioResult> result = timed.isNotEmpty ? timed : untimed;
  return result.take(limit).toList(growable: false);
}

/// Builds a [YoutubeAudioResult] from one `videoRenderer` JSON node.
YoutubeAudioResult? parseVideoRenderer(Map<dynamic, dynamic> renderer) {
  final String id = (renderer['videoId'] ?? '').toString().trim();
  if (id.isEmpty) return null;
  final String title = _runsText(renderer['title']).trim();
  String author = _runsText(renderer['ownerText']).trim();
  if (author.isEmpty) author = _runsText(renderer['longBylineText']).trim();
  if (author.isEmpty) author = _runsText(renderer['shortBylineText']).trim();
  final String durationLabel =
      (renderer['lengthText']?['simpleText'] ?? '').toString();
  final String thumbnail =
      _bestThumbnail(renderer['thumbnail']?['thumbnails']) ??
      'https://i.ytimg.com/vi/$id/mqdefault.jpg';
  return YoutubeAudioResult(
    id: id,
    title: title.isEmpty ? 'Sin título' : title,
    author: author.isEmpty ? 'YouTube' : author,
    duration: parseYoutubeDurationLabel(durationLabel),
    thumbnailUrl: thumbnail,
    url: 'https://www.youtube.com/watch?v=$id',
  );
}

/// Parses YouTube duration labels: `3:28`, `1:02:03`, `11:55:00`.
Duration parseYoutubeDurationLabel(String label) {
  final List<String> parts = label
      .trim()
      .split(':')
      .map((String p) => p.trim())
      .toList();
  if (parts.length < 2) return Duration.zero;
  int totalSeconds = 0;
  for (final String part in parts) {
    final int? value = int.tryParse(part);
    if (value == null || value < 0) return Duration.zero;
    totalSeconds = totalSeconds * 60 + value;
  }
  return Duration(seconds: totalSeconds);
}

/// Parses the Innertube `browse` response for a playlist.
///
/// YouTube currently returns `lockupViewModel` nodes; older responses use
/// `playlistVideoRenderer`. Both are accepted so Android keeps working when
/// `youtube_explode_dart` cannot expand the playlist.
List<YoutubeAudioResult> parseInnertubePlaylist(
  String jsonText, {
  int limit = 12,
}) {
  final dynamic root = jsonDecode(jsonText);
  final List<YoutubeAudioResult> out = <YoutubeAudioResult>[];
  final Set<String> seen = <String>{};

  void add(YoutubeAudioResult? item) {
    if (item == null || out.length >= limit || !seen.add(item.id)) return;
    out.add(item);
  }

  void walk(dynamic node) {
    if (out.length >= limit) return;
    if (node is Map) {
      final dynamic lockup = node['lockupViewModel'];
      if (lockup is Map) add(_parsePlaylistLockup(lockup));
      final dynamic renderer = node['playlistVideoRenderer'];
      if (renderer is Map) add(parseVideoRenderer(renderer));
      for (final dynamic value in node.values) {
        walk(value);
        if (out.length >= limit) return;
      }
    } else if (node is List) {
      for (final dynamic value in node) {
        walk(value);
        if (out.length >= limit) return;
      }
    }
  }

  walk(root);
  return out.toList(growable: false);
}

YoutubeAudioResult? _parsePlaylistLockup(Map<dynamic, dynamic> lockup) {
  final String id = (lockup['contentId'] ?? '').toString().trim();
  if (id.isEmpty) return null;
  final dynamic meta = lockup['metadata']?['lockupMetadataViewModel'];
  final String title = _runsText(meta?['title']).trim();
  final String author = _playlistAuthor(
    meta?['metadata']?['contentMetadataViewModel']?['metadataRows'],
  );
  final String label = _playlistBadge(lockup['contentImage']);
  final String thumbnail =
      _bestThumbnail(
        lockup['contentImage']?['thumbnailViewModel']?['image']?['sources'],
      ) ??
      'https://i.ytimg.com/vi/$id/mqdefault.jpg';
  return YoutubeAudioResult(
    id: id,
    title: title.isEmpty ? 'Sin título' : title,
    author: author.isEmpty ? 'YouTube' : author,
    duration: parseYoutubeDurationLabel(label),
    thumbnailUrl: thumbnail,
    url: 'https://www.youtube.com/watch?v=$id',
  );
}

String _playlistAuthor(dynamic rows) {
  if (rows is! List) return '';
  for (final dynamic row in rows) {
    if (row is! Map) continue;
    final dynamic parts = row['metadataParts'];
    if (parts is! List) continue;
    for (final dynamic part in parts) {
      if (part is! Map) continue;
      final String text = _runsText(part['text']).trim();
      if (text.isNotEmpty) return text;
    }
  }
  return '';
}

String _playlistBadge(dynamic node) {
  String? found;
  final RegExp duration = RegExp(r'^\d{1,2}:\d{2}(?::\d{2})?$');
  void walk(dynamic n) {
    if (found != null) return;
    if (n is Map) {
      final dynamic badge = n['thumbnailBadgeViewModel'];
      if (badge is Map) {
        final String text = (badge['text'] ?? '').toString().trim();
        if (duration.hasMatch(text)) {
          found = text;
          return;
        }
      }
      for (final dynamic value in n.values) {
        walk(value);
        if (found != null) return;
      }
    } else if (n is List) {
      for (final dynamic value in n) {
        walk(value);
        if (found != null) return;
      }
    }
  }
  walk(node);
  return found ?? '';
}

String _runsText(dynamic node) {
  if (node is Map) {
    final dynamic runs = node['runs'];
    if (runs is List) {
      return runs
          .map((dynamic r) => (r is Map ? (r['text'] ?? '') : '').toString())
          .join();
    }
    final dynamic simple = node['simpleText'];
    if (simple != null) return simple.toString();
    final dynamic content = node['content'];
    if (content != null) return content.toString();
  }
  return '';
}

String? _bestThumbnail(dynamic thumbs) {
  if (thumbs is! List) return null;
  String? best;
  int bestWidth = -1;
  for (final dynamic t in thumbs) {
    if (t is! Map) continue;
    final String url = (t['url'] ?? '').toString().trim();
    final int width = int.tryParse((t['width'] ?? '0').toString()) ?? 0;
    if (url.isEmpty || !url.startsWith('http')) continue;
    // Prefer mid-size thumbnails (they are enough for the UI and covers).
    final int score = width <= 480 ? width : 480 - (width - 480);
    if (score > bestWidth) {
      bestWidth = score;
      best = url;
    }
  }
  return best;
}
