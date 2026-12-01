import 'package:flutter_test/flutter_test.dart';
import 'package:soundwave/features/library/services/local_video_scanner.dart';

void main() {
  group('LocalVideoScanner', () {
    test('isVideoPath recognizes supported video extensions', () {
      expect(LocalVideoScanner.isVideoPath('/storage/Movies/clip.mp4'), isTrue);
      expect(LocalVideoScanner.isVideoPath('/storage/Movies/clip.MKV'), isTrue);
      expect(LocalVideoScanner.isVideoPath('/storage/Movies/clip.mov'), isTrue);
      expect(LocalVideoScanner.isVideoPath('/storage/Movies/clip.avi'), isTrue);
      expect(LocalVideoScanner.isVideoPath('/storage/Movies/clip.webm'), isTrue);
      expect(LocalVideoScanner.isVideoPath('/storage/Movies/clip.m4v'), isTrue);
    });

    test('isVideoPath rejects non-video files', () {
      expect(LocalVideoScanner.isVideoPath('/storage/Music/song.mp3'), isFalse);
      expect(LocalVideoScanner.isVideoPath('/storage/Music/song.m4a'), isFalse);
      expect(LocalVideoScanner.isVideoPath('/storage/docs/readme.txt'), isFalse);
      expect(LocalVideoScanner.isVideoPath('/storage/Movies/noext'), isFalse);
    });
  });
}
