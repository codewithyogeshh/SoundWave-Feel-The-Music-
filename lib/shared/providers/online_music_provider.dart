import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:soundwave/features/online/services/online_music_service.dart';
import 'package:soundwave/features/player/models/song_model.dart';
import 'package:soundwave/features/player/services/queue_variety.dart';
import 'package:soundwave/features/player/services/recommendation_service.dart';
import 'package:soundwave/shared/providers/library_provider.dart';

/// Provider for trending online tracks (auto-cached)
final onlineTrendingProvider = FutureProvider<List<SongModel>>((ref) async {
  return OnlineMusicService.getTrendingSongs();
});

/// Family provider for genre-specific online tracks
final onlineGenreSongsProvider =
    FutureProvider.family<List<SongModel>, String>((ref, genre) async {
  return OnlineMusicService.getGenreSongs(genre);
});

/// Recommendations for the song that is playing.
///
/// The device comes first — downloaded songs, the scanned library, favourites
/// and listening history — so the shelf still fills with real suggestions when
/// the phone has no signal. The online "similar vibe" tracks are folded in for
/// discovery on top of that.
final recommendedSongsProvider =
    FutureProvider.family<List<SongModel>, SongModel>((ref, currentSong) async {
  final library = ref.watch(libraryProvider);

  final online = await QueueVariety.similarVibeSongs(currentSong, limit: 12);

  final suggestions = RecommendationService.instance.suggest(
    seed: currentSong,
    candidates: [...library.downloadedSongs, ...library.allSongs],
    onlineCandidates: online,
    history: library.recentlyPlayedSongs,
    favouriteIds: library.favoriteIds,
    limit: 8,
  );

  return [for (final suggestion in suggestions) suggestion.song];
});
