import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:soundwave/features/online/services/download_service.dart';
import 'package:soundwave/features/online/services/online_music_service.dart';
import 'package:soundwave/shared/providers/library_provider.dart';
import 'package:soundwave/shared/providers/player_provider.dart';

/// Pauses playback when wired headphones are pulled out or a Bluetooth
/// headset disconnects (the Android "becoming noisy" event).
final pauseOnHeadphoneUnplugProvider =
    NotifierProvider<PauseOnHeadphoneUnplugNotifier, bool>(
      PauseOnHeadphoneUnplugNotifier.new,
    );

class PauseOnHeadphoneUnplugNotifier extends Notifier<bool> {
  @override
  bool build() {
    bool saved = true;
    try {
      saved = ref.read(storageServiceProvider).getPauseOnHeadphoneUnplug();
      ref.read(audioHandlerProvider).pauseOnHeadphoneUnplug = saved;
    } catch (_) {
      // Storage or the audio engine is not available (isolated tests).
    }
    return saved;
  }

  Future<void> setEnabled(bool value) async {
    state = value;
    try {
      ref.read(audioHandlerProvider).pauseOnHeadphoneUnplug = value;
    } catch (_) {}
    try {
      await ref.read(storageServiceProvider).setPauseOnHeadphoneUnplug(value);
    } catch (_) {}
  }
}

/// Battery saver skips the ambient background glow and the platform
/// equalizer/loudness DSP so the phone does less work while music plays.
final batterySaverProvider = NotifierProvider<BatterySaverNotifier, bool>(
  BatterySaverNotifier.new,
);

class BatterySaverNotifier extends Notifier<bool> {
  @override
  bool build() {
    bool saved = false;
    try {
      saved = ref.read(storageServiceProvider).getBatterySaver();
      ref.read(audioHandlerProvider).setBatterySaver(saved);
    } catch (_) {
      // Storage or the audio engine is not available (isolated tests).
    }
    return saved;
  }

  Future<void> setEnabled(bool value) async {
    state = value;
    try {
      ref.read(audioHandlerProvider).setBatterySaver(value);
    } catch (_) {}
    try {
      await ref.read(storageServiceProvider).setBatterySaver(value);
    } catch (_) {}
  }
}

/// Stops playback at 15% battery while the phone is not charging.
final pauseOnLowBatteryProvider =
    NotifierProvider<PauseOnLowBatteryNotifier, bool>(
      PauseOnLowBatteryNotifier.new,
    );

class PauseOnLowBatteryNotifier extends Notifier<bool> {
  @override
  bool build() {
    try {
      return ref.read(storageServiceProvider).getPauseOnLowBattery();
    } catch (_) {
      return true;
    }
  }

  Future<void> setEnabled(bool value) async {
    state = value;
    try {
      await ref.read(storageServiceProvider).setPauseOnLowBattery(value);
    } catch (_) {}
  }
}

/// Stops playback when the app is swiped away from recent apps.
final stopWhenAppClosedProvider =
    NotifierProvider<StopWhenAppClosedNotifier, bool>(
      StopWhenAppClosedNotifier.new,
    );

class StopWhenAppClosedNotifier extends Notifier<bool> {
  @override
  bool build() {
    bool saved = false;
    try {
      saved = ref.read(storageServiceProvider).getStopWhenSwipedAway();
      ref.read(audioHandlerProvider).stopWhenTaskRemoved = saved;
    } catch (_) {}
    return saved;
  }

  Future<void> setEnabled(bool value) async {
    state = value;
    try {
      ref.read(audioHandlerProvider).stopWhenTaskRemoved = value;
    } catch (_) {}
    try {
      await ref.read(storageServiceProvider).setStopWhenSwipedAway(value);
    } catch (_) {}
  }
}

/// Where new downloads are saved. Picked once in Settings so the app never has
/// to ask again: tapping download simply starts the download there.
final downloadDestinationProvider =
    NotifierProvider<DownloadDestinationNotifier, DownloadDestination>(
      DownloadDestinationNotifier.new,
    );

class DownloadDestinationNotifier extends Notifier<DownloadDestination> {
  @override
  DownloadDestination build() {
    try {
      return ref.read(storageServiceProvider).getDownloadDestination() == 'phone'
          ? DownloadDestination.phoneStorage
          : DownloadDestination.inApp;
    } catch (_) {
      return DownloadDestination.inApp;
    }
  }

  Future<void> setDestination(DownloadDestination destination) async {
    state = destination;
    try {
      await ref
          .read(storageServiceProvider)
          .setDownloadDestination(
            destination == DownloadDestination.phoneStorage ? 'phone' : 'inApp',
          );
    } catch (_) {}
  }
}

/// When on, queued downloads pause on mobile data and resume over Wi-Fi.
final wifiOnlyDownloadsProvider =
    NotifierProvider<WifiOnlyDownloadsNotifier, bool>(
      WifiOnlyDownloadsNotifier.new,
    );

class WifiOnlyDownloadsNotifier extends Notifier<bool> {
  @override
  bool build() {
    try {
      return ref.read(storageServiceProvider).getWifiOnlyDownloads();
    } catch (_) {
      return true;
    }
  }

  Future<void> setEnabled(bool value) async {
    state = value;
    try {
      await ref.read(storageServiceProvider).setWifiOnlyDownloads(value);
    } catch (_) {}
  }
}

/// How slowly the volume rises when a song starts and falls when it pauses.
/// [Duration.zero] plays and stops instantly; the default is 0.7 seconds.
final audioFadeProvider = NotifierProvider<AudioFadeNotifier, Duration>(
  AudioFadeNotifier.new,
);

class AudioFadeNotifier extends Notifier<Duration> {
  @override
  Duration build() {
    int savedMs = 700;
    try {
      savedMs = ref.read(storageServiceProvider).getAudioFadeMs();
      ref
          .read(audioHandlerProvider)
          .setFadeDuration(Duration(milliseconds: savedMs));
    } catch (_) {
      // Storage or the audio engine is not available (isolated tests).
    }
    return Duration(milliseconds: savedMs);
  }

  Future<void> setDuration(Duration duration) async {
    state = duration;
    try {
      ref.read(audioHandlerProvider).setFadeDuration(duration);
    } catch (_) {}
    try {
      await ref
          .read(storageServiceProvider)
          .setAudioFadeMs(duration.inMilliseconds);
    } catch (_) {}
  }
}

/// Blends the end of a song into the start of the next one. The next track is
/// already loaded when the blend begins, so there is never a silent gap.
final crossfadeProvider = NotifierProvider<CrossfadeNotifier, bool>(
  CrossfadeNotifier.new,
);

class CrossfadeNotifier extends Notifier<bool> {
  @override
  bool build() {
    bool saved = true;
    try {
      final storage = ref.read(storageServiceProvider);
      saved = storage.getCrossfadeEnabled();
      ref
          .read(audioHandlerProvider)
          .setCrossfade(
            enabled: saved,
            duration: Duration(milliseconds: storage.getCrossfadeMs()),
          );
    } catch (_) {
      // Storage or the audio engine is not available (isolated tests).
    }
    return saved;
  }

  Future<void> setEnabled(bool value) async {
    state = value;
    try {
      ref.read(audioHandlerProvider).setCrossfade(enabled: value);
    } catch (_) {}
    try {
      await ref.read(storageServiceProvider).setCrossfadeEnabled(value);
    } catch (_) {}
  }
}

/// How many seconds a crossfade lasts. Only 2, 4, 6 or 8 seconds are offered
/// in Settings, and the choice is saved so it survives a restart.
final crossfadeLengthProvider =
    NotifierProvider<CrossfadeLengthNotifier, Duration>(
      CrossfadeLengthNotifier.new,
    );

class CrossfadeLengthNotifier extends Notifier<Duration> {
  static const List<Duration> options = [
    Duration(seconds: 2),
    Duration(seconds: 4),
    Duration(seconds: 6),
    Duration(seconds: 8),
  ];

  /// Nearest offered length, so an old or odd saved value still lands on one
  /// of the four choices.
  static Duration snap(Duration value) {
    var best = options[1];
    var bestDiff = (best - value).inMilliseconds.abs();
    for (final option in options) {
      final diff = (option - value).inMilliseconds.abs();
      if (diff < bestDiff) {
        best = option;
        bestDiff = diff;
      }
    }
    return best;
  }

  @override
  Duration build() {
    var saved = options[1];
    try {
      final storage = ref.read(storageServiceProvider);
      saved = snap(Duration(milliseconds: storage.getCrossfadeMs()));
      ref.read(audioHandlerProvider).setCrossfade(duration: saved);
    } catch (_) {
      // Storage or the audio engine is not available (isolated tests).
    }
    return saved;
  }

  Future<void> setDuration(Duration duration) async {
    final value = snap(duration);
    state = value;
    try {
      ref.read(audioHandlerProvider).setCrossfade(duration: value);
    } catch (_) {}
    try {
      await ref
          .read(storageServiceProvider)
          .setCrossfadeMs(value.inMilliseconds);
    } catch (_) {}
  }
}

/// When on, ExoPlayer (Android) skips silent passages so tracks with long
/// quiet gaps feel snappier. A no-op on platforms without the effect.
final skipSilenceProvider =
    NotifierProvider<SkipSilenceNotifier, bool>(SkipSilenceNotifier.new);

class SkipSilenceNotifier extends Notifier<bool> {
  @override
  bool build() {
    bool saved = false;
    try {
      saved = ref.read(storageServiceProvider).getSkipSilenceEnabled();
    } catch (_) {
      // Storage is not available (isolated tests).
    }
    return saved;
  }

  Future<void> setEnabled(bool value) async {
    state = value;
    try {
      await ref.read(storageServiceProvider).setSkipSilenceEnabled(value);
    } catch (_) {}
  }
}

/// Picks the 320 kbps or 160 kbps CDN stream for online tracks.
final highQualityStreamProvider =
    NotifierProvider<HighQualityStreamNotifier, bool>(
      HighQualityStreamNotifier.new,
    );

/// When on, the app never touches the network: only local and downloaded
/// audio is used, and online search/trending are disabled.
final offlineModeProvider =
    NotifierProvider<OfflineModeNotifier, bool>(OfflineModeNotifier.new);

class OfflineModeNotifier extends Notifier<bool> {
  @override
  bool build() {
    bool saved = false;
    try {
      saved = ref.read(storageServiceProvider).getOfflineMode();
      OnlineMusicService.offlineMode = saved;
    } catch (_) {
      // Storage unavailable (isolated tests) — stay online by default.
    }
    return saved;
  }

  Future<void> setEnabled(bool value) async {
    state = value;
    OnlineMusicService.offlineMode = value;
    try {
      await ref.read(storageServiceProvider).setOfflineMode(value);
    } catch (_) {}
  }
}

class HighQualityStreamNotifier extends Notifier<bool> {
  @override
  bool build() {
    bool saved = true;
    try {
      saved = ref.read(storageServiceProvider).getHighQualityStreams();
    } catch (_) {
      // Storage unavailable (isolated tests) — keep the 320 kbps default.
    }
    OnlineMusicService.highQualityStreams = saved;
    return saved;
  }

  Future<void> setEnabled(bool value) async {
    state = value;
    OnlineMusicService.highQualityStreams = value;
    try {
      await ref.read(storageServiceProvider).setHighQualityStreams(value);
    } catch (_) {}
  }
}


/// Toggles iOS-style translucent "Liquid Glass" material surfaces (blur,
/// translucency, highlights) across the app. Persisted in storage.
final liquidGlassProvider =
    NotifierProvider<LiquidGlassNotifier, bool>(LiquidGlassNotifier.new);

class LiquidGlassNotifier extends Notifier<bool> {
  @override
  bool build() {
    try {
      return ref.read(storageServiceProvider).getLiquidGlass();
    } catch (_) {
      return false;
    }
  }

  Future<void> setEnabled(bool value) async {
    state = value;
    try {
      await ref.read(storageServiceProvider).setLiquidGlass(value);
    } catch (_) {}
  }
}
