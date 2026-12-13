import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:soundwave/features/maintenance/models/maintenance_config.dart';
import 'package:soundwave/features/maintenance/services/maintenance_service.dart';
import 'package:soundwave/features/online/services/online_music_service.dart';
import 'package:soundwave/shared/providers/library_provider.dart';

class MaintenanceState {
  const MaintenanceState({
    this.config = MaintenanceConfig.disabled,
    this.checking = false,
    this.offlineAcknowledged = false,
  });

  final MaintenanceConfig config;
  final bool checking;

  /// The user chose to keep using downloaded songs while maintenance runs.
  final bool offlineAcknowledged;

  bool get active => config.activeNow;

  /// Shows the full maintenance screen. Offline playback, when allowed, lets
  /// the user continue into the app instead.
  bool get blocksApp =>
      active && !(config.allowOfflinePlayback && offlineAcknowledged);

  MaintenanceState copyWith({
    MaintenanceConfig? config,
    bool? checking,
    bool? offlineAcknowledged,
  }) {
    return MaintenanceState(
      config: config ?? this.config,
      checking: checking ?? this.checking,
      offlineAcknowledged: offlineAcknowledged ?? this.offlineAcknowledged,
    );
  }
}

final maintenanceProvider =
    NotifierProvider<MaintenanceNotifier, MaintenanceState>(
      MaintenanceNotifier.new,
    );

/// Keeps the maintenance switch fresh without any user action.
///
/// While maintenance is on it re-checks every 45 seconds, so the app returns
/// to normal as soon as the config file is switched off. Otherwise it checks
/// every 5 minutes, and startup/resume checks run outside this timer.
class MaintenanceNotifier extends Notifier<MaintenanceState> {
  Timer? _timer;
  bool _checking = false;
  bool _disposed = false;

  @override
  MaintenanceState build() {
    ref.onDispose(() {
      _disposed = true;
      _timer?.cancel();
    });

    final initial = MaintenanceState(
      config: _readCache() ?? MaintenanceConfig.disabled,
    );
    _applyNetworkGate(initial);
    _scheduleNextCheck(initial);
    return initial;
  }

  MaintenanceConfig? _readCache() {
    try {
      return MaintenanceService.readCache(
        ref.read(storageServiceProvider).prefs,
      );
    } catch (_) {
      return null;
    }
  }

  /// [showProgress] is only set from the "Try again" button. Background
  /// checks stay silent, so the notice never flickers a spinner every 45s.
  Future<void> refresh({bool showProgress = false}) async {
    if (_checking || _disposed) return;
    _checking = true;
    if (showProgress) state = state.copyWith(checking: true);

    final config = await MaintenanceService.fetch();
    _checking = false;
    if (_disposed) return;

    if (config != null) {
      try {
        await MaintenanceService.writeCache(
          ref.read(storageServiceProvider).prefs,
          config,
        );
      } catch (_) {}

      // A new maintenance window always starts on the full screen again.
      final acknowledged =
          config.activeNow &&
          config.allowOfflinePlayback &&
          state.offlineAcknowledged;
      state = MaintenanceState(
        config: config,
        offlineAcknowledged: acknowledged,
      );
    } else {
      state = state.copyWith(checking: false);
    }

    _applyNetworkGate(state);
    _scheduleNextCheck(state);
  }

  /// Lets the user into the app with downloaded music when the config allows it.
  void acknowledgeOffline() {
    if (!state.active || !state.config.allowOfflinePlayback) return;
    state = state.copyWith(offlineAcknowledged: true);
    _applyNetworkGate(state);
  }

  void _scheduleNextCheck(MaintenanceState current) {
    _timer?.cancel();
    final delay = current.active
        ? const Duration(seconds: 45)
        : const Duration(minutes: 5);
    _timer = Timer(delay, refresh);
  }

  /// Maintenance pauses online requests. Local and downloaded audio keeps
  /// working, and the user's saved Offline Mode choice comes back after it ends.
  void _applyNetworkGate(MaintenanceState current) {
    try {
      OnlineMusicService.offlineMode = current.active
          ? true
          : ref.read(storageServiceProvider).getOfflineMode();
    } catch (_) {
      // Storage is not ready (tests): leave the static flag untouched.
    }
  }
}
