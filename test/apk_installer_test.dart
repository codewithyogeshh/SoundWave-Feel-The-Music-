import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:soundwave/features/update/services/apk_checksum.dart';
import 'package:soundwave/features/update/services/apk_installer.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const pathProvider = MethodChannel('plugins.flutter.io/path_provider');

  late Directory dir;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('soundwave_installer_test');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pathProvider, (call) async => dir.path);
  });

  tearDown(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pathProvider, null);
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  test(
    'a wrong checksum deletes the file, retries once, then throws',
    () async {
      var requests = 0;
      final client = MockClient.streaming((request, body) async {
        requests++;
        final bytes = utf8.encode('corrupt download $requests');
        return http.StreamedResponse(
          Stream.value(bytes),
          200,
          contentLength: bytes.length,
        );
      });

      await expectLater(
        ApkInstaller.download(
          'https://example.com/soundwave.apk',
          '1.7.71',
          // Never the hash of the bytes served above.
          expectedSha256: '0' * 64,
          client: client,
        ),
        throwsA(isA<ApkChecksumException>()),
      );

      // Once for the first transfer plus the single retry, and no install.
      expect(requests, 2);

      final cached = File('${dir.path}/updates/soundwave-1.7.71.apk');
      expect(await cached.exists(), isFalse);
    },
  );
}
