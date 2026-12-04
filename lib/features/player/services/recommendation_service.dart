import 'package:soundwave/features/player/models/song_model.dart';
import 'package:soundwave/features/player/services/queue_variety.dart';

/// Lightweight, on-device recommendation helper.
///
/// It blends three signals:
/// 1. the current track's vibe (artist / genre / duration),
/// 2. the user's listening history (taste profile built from recently played
///    songs), and
/// 3. novelty (avoiding immediate repeats and over-representing one artist).
///
/// Everything runs locally and synchronously on small lists; callers are
/// expected to run it on a background isolate when the candidate pool is
/// large.
class RecommendationService {
  RecommendationService._();

  /// Builds a taste profile from the songs the user has actually played.
  static TasteProfile buildProfile(List<SongModel> history) {
    return TasteProfile.fromSongs(history);
  }

  /// Returns up to [limit] recommended songs for [seed], chosen from
  /// [candidates], ranked by vibe + taste + novelty.
  static List<SongModel> recommendNext({
    required SongModel seed,
    required List<SongModel> candidates,
    required List<SongModel> history,
    int limit = 12,
    Map<String, int> skipCountsSongs = const {},
    Map<String, int> skipCountsArtists = const {},
    Map<String, int> skipCountsGenres = const {},
  }) {
    final profile = TasteProfile.fromSongs(history);
    final recentIds = history.take(20).map((s) => s.id).toSet();

    final scored = <_ScoredSong>[];
    for (final candidate in candidates) {
      if (candidate.id.isEmpty || candidate.id == seed.id) continue;
      if (QueueVariety.sameFamily(candidate, seed)) continue;

      var score = 0.0;

      final candidateArtist = QueueVariety.artistKey(candidate.artist);
      final seedArtist = QueueVariety.artistKey(seed.artist);
      // Weights tuned after comparing against the old artist/genre-only
      // approach: reduce over-reliance on the exact artist (which caused
      // repetitive skips) and let the listener's taste profile drive more of
      // the ranking, while still anchoring on the current track's genre.
      if (candidateArtist.isNotEmpty && candidateArtist == seedArtist) {
        score += 3.0;
      }
      if (candidate.genre.isNotEmpty &&
          candidate.genre.toLowerCase() == seed.genre.toLowerCase()) {
        score += 2.0;
      }

      final artistWeight = profile.artistWeights[candidateArtist] ?? 0;
      score += artistWeight * 1.0;
      final genreWeight =
          profile.genreWeights[candidate.genre.toLowerCase()] ?? 0;
      score += genreWeight * 0.8;

      if (candidate.isFavorite) score += 1.2;

      if (seed.duration.inSeconds > 0 && candidate.duration.inSeconds > 0) {
        final ratio =
            candidate.duration.inSeconds / seed.duration.inSeconds;
        if (ratio >= 0.7 && ratio <= 1.35) score += 0.5;
      }

      // Stronger recency penalty to avoid immediate repeats that drive skips.
      if (recentIds.contains(candidate.id)) score -= 10.0;

      // Penalise tracks/artists/genres the user frequently skips (plays under
      // 30 seconds). Counts are stored per song/artist/genre.
      final songSkips = skipCountsSongs[candidate.id] ?? 0;
      final artistSkips =
          skipCountsArtists[QueueVariety.artistKey(candidate.artist)] ?? 0;
      final genreSkips =
          skipCountsGenres[candidate.genre.toLowerCase()] ?? 0;
      final skipPenalty = (songSkips * 2.0 + artistSkips * 1.0 + genreSkips * 0.5)
          .clamp(0.0, 12.0);
      score -= skipPenalty;

      scored.add(_ScoredSong(candidate, score));
    }

    scored.sort((a, b) => b.score.compareTo(a.score));

    final picked = <SongModel>[];
    final usedIds = <String>{seed.id};
    for (final entry in scored) {
      if (picked.length >= limit) break;
      final candidate = entry.song;
      if (usedIds.contains(candidate.id)) continue;
      if (picked.any((p) => QueueVariety.sameFamily(p, candidate))) continue;

      final artistKey = QueueVariety.artistKey(candidate.artist);
      if (artistKey.isNotEmpty &&
          picked
                  .where((p) => QueueVariety.artistKey(p.artist) == artistKey)
                  .length >=
              3) {
        continue;
      }

      picked.add(candidate);
      usedIds.add(candidate.id);
    }

    return picked;
  }
}

class TasteProfile {
  final Map<String, int> artistWeights;
  final Map<String, int> genreWeights;

  const TasteProfile({
    required this.artistWeights,
    required this.genreWeights,
  });

  factory TasteProfile.fromSongs(List<SongModel> history) {
    final artistWeights = <String, int>{};
    final genreWeights = <String, int>{};

    // More recent plays carry more weight.
    final reversed = history.reversed.toList();
    for (var i = 0; i < reversed.length; i++) {
      final song = reversed[i];
      final weight = (reversed.length - i).clamp(1, 100);

      final artist = QueueVariety.artistKey(song.artist);
      if (artist.isNotEmpty) {
        artistWeights[artist] = (artistWeights[artist] ?? 0) + weight;
      }
      if (song.genre.isNotEmpty) {
        final genre = song.genre.toLowerCase();
        genreWeights[genre] = (genreWeights[genre] ?? 0) + weight;
      }
    }

    return TasteProfile(
      artistWeights: artistWeights,
      genreWeights: genreWeights,
    );
  }
}

class _ScoredSong {
  final SongModel song;
  final double score;

  _ScoredSong(this.song, this.score);
}