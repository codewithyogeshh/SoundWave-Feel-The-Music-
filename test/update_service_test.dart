import 'package:flutter_test/flutter_test.dart';
import 'package:soundwave/features/update/services/update_service.dart';

void main() {
  group('UpdateService.isNewer', () {
    test('newer patch wins', () {
      expect(UpdateService.isNewer('1.7.98', '1.7.97'), isTrue);
    });

    test('equal versions are not newer', () {
      expect(UpdateService.isNewer('1.7.97', '1.7.97'), isFalse);
    });

    test('older candidate is not newer', () {
      expect(UpdateService.isNewer('1.7.96', '1.7.97'), isFalse);
    });

    test('handles different segment counts', () {
      expect(UpdateService.isNewer('1.8', '1.7.99'), isTrue);
    });
  });

  group('UpdateService.parseRelease', () {
    const installed = '1.7.97';

    test('returns null when not newer', () {
      final info = UpdateService.parseRelease({
        'tag_name': 'v1.7.97',
        'html_url': 'https://example.com/release',
        'assets': [],
      }, installed);
      expect(info, isNull);
    });

    test('returns null when tag missing', () {
      final info = UpdateService.parseRelease({
        'html_url': 'https://example.com/release',
        'assets': [],
      }, installed);
      expect(info, isNull);
    });

    test('selects apk download url and checksum', () {
      final sha =
          '7b66cfa76b7c2e31462db10aac6e7e01d2ce1aeb6909202087566e4363afe679';
      final info = UpdateService.parseRelease({
        'tag_name': 'v1.7.98',
        'html_url': 'https://example.com/release',
        'assets': [
          {
            'name': 'soundwave-v1.7.98.apk',
            'browser_download_url':
                'https://example.com/soundwave-v1.7.98.apk',
            'digest': 'sha256:$sha',
          },
          {
            'name': 'soundwave-v1.7.98.apk.sha256',
            'browser_download_url':
                'https://example.com/soundwave-v1.7.98.apk.sha256',
          },
        ],
      }, installed);

      expect(info, isNotNull);
      expect(info!.version, '1.7.98');
      expect(info.currentVersion, installed);
      expect(info.downloadUrl, 'https://example.com/soundwave-v1.7.98.apk');
      expect(info.sha256, sha);
      expect(info.checksumUrl, isNull);
    });

    test('falls back to release url and checksum url when no digest', () {
      final info = UpdateService.parseRelease({
        'tag_name': 'v1.7.98',
        'html_url': 'https://example.com/release',
        'assets': [
          {
            'name': 'soundwave-v1.7.98.apk',
            'browser_download_url':
                'https://example.com/soundwave-v1.7.98.apk',
          },
          {
            'name': 'soundwave-v1.7.98.apk.sha256',
            'browser_download_url':
                'https://example.com/soundwave-v1.7.98.apk.sha256',
          },
        ],
      }, installed);

      expect(info, isNotNull);
      expect(info!.downloadUrl, 'https://example.com/soundwave-v1.7.98.apk');
      expect(info.sha256, isNull);
      expect(info.checksumUrl,
          'https://example.com/soundwave-v1.7.98.apk.sha256');
    });
  });
}
