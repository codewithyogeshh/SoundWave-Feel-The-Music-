import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:soundwave/features/library/services/library_storage_service.dart';
import 'package:soundwave/shared/providers/library_provider.dart';
import 'package:soundwave/shared/providers/playback_prefs_provider.dart';
import 'package:soundwave/shared/providers/search_provider.dart';
import 'package:soundwave/features/online/services/online_music_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('OfflineMode storage', () {
    test('defaults to false', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final storage = LibraryStorageService(prefs);
      expect(storage.getOfflineMode(), isFalse);
    });

    test('round-trips through set/get', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final storage = LibraryStorageService(prefs);

      await storage.setOfflineMode(true);
      expect(storage.getOfflineMode(), isTrue);

      await storage.setOfflineMode(false);
      expect(storage.getOfflineMode(), isFalse);
    });
  });

  group('offlineModeProvider', () {
    test('reads initial value from storage', () async {
      SharedPreferences.setMockInitialValues({'sw_offline_mode': true});
      final prefs = await SharedPreferences.getInstance();
      final storage = LibraryStorageService(prefs);

      final container = ProviderContainer(
        overrides: [storageServiceProvider.overrideWithValue(storage)],
      );
      addTearDown(container.dispose);

      expect(container.read(offlineModeProvider), isTrue);
      expect(OnlineMusicService.offlineMode, isTrue);

      OnlineMusicService.offlineMode = false;
    });

    test('setEnabled updates state, storage and static flag', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final storage = LibraryStorageService(prefs);

      final container = ProviderContainer(
        overrides: [storageServiceProvider.overrideWithValue(storage)],
      );
      addTearDown(container.dispose);

      OnlineMusicService.offlineMode = false;

      await container.read(offlineModeProvider.notifier).setEnabled(true);
      expect(container.read(offlineModeProvider), isTrue);
      expect(storage.getOfflineMode(), isTrue);
      expect(OnlineMusicService.offlineMode, isTrue);

      await container.read(offlineModeProvider.notifier).setEnabled(false);
      expect(container.read(offlineModeProvider), isFalse);
      expect(storage.getOfflineMode(), isFalse);
      expect(OnlineMusicService.offlineMode, isFalse);
    });
  });

  group('OnlineMusicService offline fallback', () {
    tearDown(() => OnlineMusicService.offlineMode = false);

    test('searchPage returns empty when offline', () async {
      OnlineMusicService.offlineMode = true;
      final page = await OnlineMusicService.searchPage('kesariya');
      expect(page.songs, isEmpty);
      expect(page.hasMore, isFalse);
    });

    test('getTrendingSongs returns empty when offline', () async {
      OnlineMusicService.offlineMode = true;
      final songs = await OnlineMusicService.getTrendingSongs();
      expect(songs, isEmpty);
    });
  });

  group('SearchNotifier offline fallback', () {
    tearDown(() => OnlineMusicService.offlineMode = false);

    test('online results and trending stay empty when offline', () async {
      SharedPreferences.setMockInitialValues({'sw_offline_mode': true});
      final prefs = await SharedPreferences.getInstance();
      final storage = LibraryStorageService(prefs);

      OnlineMusicService.offlineMode = true;

      final container = ProviderContainer(
        overrides: [storageServiceProvider.overrideWithValue(storage)],
      );
      addTearDown(container.dispose);

      await Future<void>.delayed(const Duration(milliseconds: 100));

      final notifier = container.read(searchProvider.notifier);
      await notifier.submitSearch('kesariya');

      expect(container.read(searchProvider).onlineResults, isEmpty);
      expect(container.read(searchProvider).trendingOnline, isEmpty);
    });
  });
}
