import 'package:flutter/foundation.dart';
import 'package:youtube_explode_dart/youtube_explode_dart.dart';

class YouTubeVideo {
  final String id;
  final String title;
  final String author;
  final Duration duration;
  final String thumbnailUrl;

  const YouTubeVideo({
    required this.id,
    required this.title,
    required this.author,
    required this.duration,
    required this.thumbnailUrl,
  });
}

class YouTubeSearchService {
  static final YoutubeExplode _yt = YoutubeExplode();

  static Future<List<YouTubeVideo>> search(String query) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return const [];

    try {
      final results = await _yt.search.search(trimmed);
      final videos = <YouTubeVideo>[];
      for (final v in results) {
        videos.add(
          YouTubeVideo(
            id: v.id.value,
            title: v.title,
            author: v.author,
            duration: v.duration ?? Duration.zero,
            thumbnailUrl: v.thumbnails.highResUrl,
          ),
        );
        if (videos.length >= 25) break;
      }
      return videos;
    } catch (e) {
      debugPrint('YouTube search error: $e');
      return const [];
    }
  }

  static void dispose() {
    _yt.close();
  }
}
