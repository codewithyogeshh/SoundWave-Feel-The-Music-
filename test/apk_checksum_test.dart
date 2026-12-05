import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:soundwave/features/update/services/apk_checksum.dart';

void main() {
  group('ApkChecksum.parse', () {
    const sha =
        'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad';

    test('reads GitHub release asset digests', () {
      expect(ApkChecksum.parse('sha256:$sha'), sha);
      expect(ApkChecksum.parse('SHA256:${sha.toUpperCase()}'), sha);
    });

    test('reads plain hex and sha256sum lines', () {
      expect(ApkChecksum.parse(sha), sha);
      expect(ApkChecksum.parse('  $sha  soundwave-v1.7.70.apk\n'), sha);
    });

    test('rejects missing or malformed checksums', () {
      expect(ApkChecksum.parse(null), isNull);
      expect(ApkChecksum.parse(''), isNull);
      expect(ApkChecksum.parse('sha256:'), isNull);
      expect(ApkChecksum.parse('not-a-checksum'), isNull);
      // 63 hex characters is one short of a SHA-256.
      expect(ApkChecksum.parse(sha.substring(1)), isNull);
    });
  });

  group('ApkChecksum.ofFile', () {
    late Directory dir;

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('soundwave_checksum_test');
    });

    tearDown(() async {
      if (await dir.exists()) await dir.delete(recursive: true);
    });

    test('hashes a file without loading it all in memory', () async {
      final file = File('${dir.path}/abc.apk');
      await file.writeAsBytes('abc'.codeUnits);

      // NIST test vector for SHA-256("abc").
      const expected =
          'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad';
      expect(await ApkChecksum.ofFile(file), expected);
      expect(await ApkChecksum.matches(file, 'sha256:$expected'), isTrue);
      expect(await ApkChecksum.matches(file, '0' * 64), isFalse);
    });

    test('a changed byte breaks the match', () async {
      final file = File('${dir.path}/changed.apk');
      await file.writeAsBytes('abc'.codeUnits);
      final expected = await ApkChecksum.ofFile(file);

      await file.writeAsBytes('abd'.codeUnits);
      expect(await ApkChecksum.matches(file, expected), isFalse);
    });
  });
}
