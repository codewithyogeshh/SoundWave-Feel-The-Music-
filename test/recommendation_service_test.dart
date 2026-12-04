import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:soundwave/features/player/models/song_model.dart';
import 'package:soundwave/features/player/services/recommendation_service.dart';

SongModel _song(
  String id, {
  String? title,
  String artist = '',
  String album = '',
  String genre = 'Pop',
  bool isLocal = false,
}) {
  return SongModel(
    id: id,
    title: title ?? 'Title $id',
    artist: artist,
    album: album,
    duration: const Duration(minutes: 3),
    audioPath: '/music/$id.m4a',
    genre: genre,
    isLocal: isLocal,
  );
}

void main() {
  late RecommendationService service;

  setUp(() {
    // Seeded so the exploration bonus cannot make the assertions flaky.
    service = RecommendationService(random: Random(7));
  });

  test('prefers the same artist and says why', () {
    final seed = _song(
      'seed',
      title: 'Kesariya',
      artist: 'Arijit Singh',
      genre: 'Romantic',
    );
    final sameArtist = _song('a1', artist: 'Arijit Singh', genre: 'Pop');
    final other = _song('b1', artist: 'Badshah', genre: 'Party');

    final result = service.suggest(
      seed: seed,
      candidates: [other, sameArtist],
      limit: 5,
    );

    expect(result.first.song.id, 'a1');
    expect(result.first.reason, 'More from Arijit Singh');
  });

  test('never returns the seed, another version of it, or a queued song', () {
    final seed = _song('seed', title: 'Kesariya', artist: 'Arijit Singh');
    final remix = _song(
      'r1',
      title: 'Kesariya Lofi Remix',
      artist: 'Arijit Singh',
    );
    final queued = _song('q1', artist: 'Arijit Singh');
    final fresh = _song('f1', artist: 'Arijit Singh');

    final result = service.suggest(
      seed: seed,
      candidates: [seed, remix, queued, fresh],
      queued: [queued],
      limit: 5,
    );

    final ids = result.map((suggestion) => suggestion.song.id).toList();
    expect(ids, isNot(contains('seed')));
    expect(ids, isNot(contains('r1')));
    expect(ids, isNot(contains('q1')));
    expect(ids, contains('f1'));
  });

  test('a favourite and a played artist both outrank a stranger', () {
    final seed = _song('seed', artist: 'Arijit Singh', genre: 'Romantic');
    final favourite = _song('fav', artist: 'Neha Kakkar', genre: 'Party');
    final playedArtist = _song(
      'hist',
      artist: 'Shreya Ghoshal',
      genre: 'Classical',
    );
    final stranger = _song('str', artist: 'Unknown Stranger', genre: 'Metal');

    final result = service.suggest(
      seed: seed,
      candidates: [stranger, favourite, playedArtist],
      history: [
        _song('h1', artist: 'Shreya Ghoshal'),
        _song('h2', artist: 'Shreya Ghoshal'),
      ],
      favouriteIds: {'fav'},
      limit: 3,
    );

    expect(result.map((suggestion) => suggestion.song.id).take(2).toSet(), {
      'fav',
      'hist',
    });
    expect(result.last.song.id, 'str');
  });

  test('caps one artist so a batch never becomes a single-artist repeat', () {
    final seed = _song('seed', artist: 'Arijit Singh');
    final sameArtist = [
      for (var index = 0; index < 6; index++)
        _song('a$index', artist: 'Arijit Singh'),
    ];

    final result = service.suggest(
      seed: seed,
      candidates: sameArtist,
      limit: 10,
    );

    expect(result.length, 3);
  });

  test('still suggests device songs when the catalog is unreachable', () {
    final seed = _song(
      'seed',
      artist: 'Arijit Singh',
      genre: 'Romantic',
      isLocal: true,
    );
    final local = [
      _song('l1', artist: 'Arijit Singh', isLocal: true),
      _song('l2', artist: 'Arijit Singh', isLocal: true),
    ];

    final result = service.suggest(seed: seed, candidates: local, limit: 4);

    expect(result, isNotEmpty);
    expect(result.every((suggestion) => suggestion.song.isLocal), isTrue);
  });
}
