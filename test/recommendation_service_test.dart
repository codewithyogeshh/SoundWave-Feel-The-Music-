import 'package:flutter_test/flutter_test.dart';
import 'package:soundwave/features/player/models/song_model.dart';
import 'package:soundwave/features/player/services/recommendation_service.dart';

SongModel song(String id, String artist, String genre) {
  return SongModel(
    id: id,
    title: id,
    artist: artist,
    duration: const Duration(minutes: 3),
    audioPath: '/tmp/$id.mp3',
    genre: genre,
  );
}

void main() {
  test('prefers same artist and genre over unrelated tracks', () {
    final seed = song('seed', 'Arijit Singh', 'Pop');
    final candidates = [
      song('a', 'Arijit Singh', 'Pop'),
      song('b', 'Neha Kakkar', 'Pop'),
      song('c', 'Unknown', 'Rock'),
    ];
    final ranked = RecommendationService.recommendNext(
      seed: seed,
      candidates: candidates,
      history: const [],
      limit: 2,
    );
    expect(ranked.first.id, 'a');
  });

  test('avoids immediately repeating recently played songs', () {
    final seed = song('seed', 'Arijit Singh', 'Pop');
    final recent = song('recent', 'Arijit Singh', 'Pop');
    final fresh = song('fresh', 'Arijit Singh', 'Pop');
    final ranked = RecommendationService.recommendNext(
      seed: seed,
      candidates: [recent, fresh],
      history: [recent],
      limit: 2,
    );
    expect(ranked.first.id, 'fresh');
  });
}
EOF
echo done