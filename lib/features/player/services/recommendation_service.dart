import 'dart:math';

import 'package:soundwave/features/player/models/song_model.dart';
import 'package:soundwave/features/player/services/queue_variety.dart';

/// A track the player can queue next, with the short reason to show beside it
/// ("More from Arijit Singh", "In your favourites").
class SongSuggestion {
  const SongSuggestion({
    required this.song,
    required this.reason,
    required this.score,
  });

  final SongModel song;
  final String reason;
  final double score;
}

/// Decides what should play next.
///
/// The pool is the device first — downloads, the scanned library, favourites and
/// listening history all work with no signal — and the online "similar vibe"
/// list is folded in as extra discovery. Scoring leans on what the listener
/// actually plays rather than the seed's artist tag alone, and a per-artist and
/// per-album cap stops a queue from becoming one artist on repeat.
///
/// Every input is injected and the only randomness comes from the supplied
/// [Random], so tests can pin the result instead of hoping for a stable order.
class RecommendationService {
  RecommendationService({Random? random}) : _random = random ?? Random();

  /// Shared instance used by the player. Tests build their own with a seeded
  /// [Random].
  static final RecommendationService instance = RecommendationService();

  final Random _random;

  /// How much each signal is worth. They are deliberately additive rather than
  /// exclusive: a favourite by the same artist outranks a stranger who only
  /// shares the genre.
  static const double _artistWeight = 0.34;
  static const double _genreWeight = 0.16;
  static const double _albumWeight = 0.12;
  static const double _favouriteWeight = 0.14;
  static const double _historyWeight = 0.10;
  static const double _tasteWeight = 0.14;
  static const double _exploreWeight = 0.06;

  /// At most this many songs by one artist make it into a single batch.
  static const int _maxPerArtist = 3;

  /// Albums that are really "no album" on device scans or the online parser.
  static const Set<String> _placeholderAlbums = {
    '',
    'single',
    'unknown',
    'unknown album',
    'soundwave originals',
    'various artists',
  };

  /// Ranks [candidates] and [onlineCandidates] for [seed] and returns the best
  /// [limit] picks, never including the seed, another version of the seed, or
  /// anything already waiting in [queued].
  List<SongSuggestion> suggest({
    required SongModel seed,
    List<SongModel> candidates = const [],
    List<SongModel> onlineCandidates = const [],
    List<SongModel> history = const [],
    Set<String> favouriteIds = const {},
    List<SongModel> queued = const [],
    int limit = 10,
  }) {
    if (limit <= 0) return const <SongSuggestion>[];

    final seedArtists = artistKeys(seed);
    final seedGenre = _genreKey(seed.genre);
    final seedAlbum = _albumKey(seed.album);
    final historyArtists = _historyArtistScores(history);
    final historyIds = {for (final song in history) song.id};

    final taken = <String>{seed.id};
    for (final song in queued) {
      taken.add(song.id);
    }

    final scored = <SongSuggestion>[];

    for (final song in [...candidates, ...onlineCandidates]) {
      if (song.id.isEmpty || !taken.add(song.id)) continue;
      if (song.title.trim().isEmpty) continue;
      // Never queue the lofi / jhankar / cover version of the song playing now.
      if (QueueVariety.sameFamily(seed, song)) continue;

      final artists = artistKeys(song);
      final sharesArtist = artists.any(seedArtists.contains);
      final sharesGenre =
          seedGenre.isNotEmpty && _genreKey(song.genre) == seedGenre;
      final albumKey = _albumKey(song.album);
      final sharesAlbum = seedAlbum.isNotEmpty && albumKey == seedAlbum;
      final isFavourite = favouriteIds.contains(song.id);
      final wasPlayed = historyIds.contains(song.id);
      final taste = artists.isEmpty
          ? 0.0
          : artists
              .map((artist) => historyArtists[artist] ?? 0)
              .reduce((a, b) => a > b ? a : b);

      var score = _random.nextDouble() * _exploreWeight;
      if (sharesArtist) score += _artistWeight;
      if (sharesGenre) score += _genreWeight;
      if (sharesAlbum) score += _albumWeight;
      if (isFavourite) score += _favouriteWeight;
      if (wasPlayed) score += _historyWeight;
      score += taste * _tasteWeight;

      scored.add(
        SongSuggestion(
          song: song,
          reason: _reasonFor(
            song: song,
            sharesArtist: sharesArtist,
            isFavourite: isFavourite,
            sharesGenre: sharesGenre,
            wasPlayed: wasPlayed,
          ),
          score: score,
        ),
      );
    }

    // Highest score first; equal scores fall back to the id so the order is
    // deterministic (List.sort is not stable).
    scored.sort((a, b) {
      final diff = b.score - a.score;
      if (diff.abs() > 1e-9) return diff > 0 ? 1 : -1;
      return a.song.id.compareTo(b.song.id);
    });

    final picked = <SongSuggestion>[];
    final perArtist = <String, int>{};
    final albums = <String>{};

    for (final suggestion in scored) {
      if (picked.length >= limit) break;

      final primary = _primaryArtist(suggestion.song);
      final used = perArtist[primary] ?? 0;
      if (primary.isNotEmpty && used >= _maxPerArtist) continue;

      final albumKey = _albumKey(suggestion.song.album);
      if (albumKey.isNotEmpty && albums.contains(albumKey)) continue;

      perArtist[primary] = used + 1;
      if (albumKey.isNotEmpty) albums.add(albumKey);
      picked.add(suggestion);
    }

    return picked;
  }

  /// Every artist name on a track, lowercased and split on the separators the
  /// catalog uses ("A, B", "A & B", "A feat. B").
  static Set<String> artistKeys(SongModel song) {
    if (song.isUnknownArtist) return const <String>{};
    return song.artist
        .split(RegExp(r'[,&/]|\bfeat\.?\b|\bft\.?\b', caseSensitive: false))
        .map((part) => part.trim().toLowerCase())
        .where((part) => part.length > 1)
        .toSet();
  }

  static String _primaryArtist(SongModel song) {
    final artists = artistKeys(song);
    if (artists.isEmpty) return '';
    var best = '';
    for (final artist in artists) {
      if (artist.length > best.length) best = artist;
    }
    return best;
  }

  static String _displayArtist(SongModel song) {
    final first = song.artist
        .split(RegExp(r'[,&/]|\bfeat\.?\b|\bft\.?\b', caseSensitive: false))
        .first
        .trim();
    return first.isEmpty ? song.artist.trim() : first;
  }

  static String _genreKey(String genre) {
    final clean = genre.trim().toLowerCase();
    if (clean.isEmpty || clean == 'online') return '';
    return clean;
  }

  static String _albumKey(String album) {
    final clean = album.trim().toLowerCase();
    if (_placeholderAlbums.contains(clean)) return '';
    return clean;
  }

  /// Artist affinity from the listening history: the most recent plays weigh
  /// most, and the result is normalised to 0..1 so it cannot outrank an exact
  /// artist match on its own.
  static Map<String, double> _historyArtistScores(List<SongModel> history) {
    if (history.isEmpty) return <String, double>{};

    final scores = <String, double>{};
    for (var index = 0; index < history.length; index++) {
      final weight = 1.0 - (index / (history.length + 1));
      for (final artist in artistKeys(history[index])) {
        scores[artist] = (scores[artist] ?? 0) + weight;
      }
    }

    var highest = 0.0;
    for (final value in scores.values) {
      if (value > highest) highest = value;
    }
    if (highest <= 0) return scores;

    return {
      for (final entry in scores.entries) entry.key: entry.value / highest,
    };
  }

  static String _reasonFor({
    required SongModel song,
    required bool sharesArtist,
    required bool isFavourite,
    required bool sharesGenre,
    required bool wasPlayed,
  }) {
    if (sharesArtist) return 'More from ${_displayArtist(song)}';
    if (isFavourite) return 'In your favourites';
    if (sharesGenre) return 'More like this';
    if (wasPlayed) return 'You played this before';
    return 'Picked for you';
  }
}
