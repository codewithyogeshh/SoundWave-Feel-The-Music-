import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:soundwave/core/dev/glass_debug.dart';

/// Frost strength behind a bottom sheet. Same value the sheet body uses, so a
/// sheet that blurs itself and a sheet that only has the shared pane look the
/// same.
const double kSheetBackdropBlur = 22;

/// The one instance the router listens to.
final sheetBackdropFrostObserver = SheetBackdropFrostObserver();

/// Route name for a sheet that blurs its own surface only. The observer skips
/// it, so the page behind it stays sharp.
const String kSelfFrostSheetRouteName = 'soundwave-self-frost-sheet';

/// Frosts the page behind every bottom sheet.
///
/// A sheet only paints a translucent glass pane. Sheets that use
/// [GlassSheetSurface] add their own blur, but the sheets that build the shared
/// [premiumSheetDecoration] pane directly (search, profile, playlist, now
/// playing) had a sharp page under them. This observer puts one backdropped
/// layer between the page and the sheet, so the page is dhūsar in every sheet
/// without touching those large files.
///
/// The layer sits below the sheet route's first overlay entry: above the page,
/// below the sheet, and below the dimming barrier, so taps and drags still
/// reach the sheet and the barrier still dismisses it.
class SheetBackdropFrostObserver extends NavigatorObserver {
  final Map<Route<dynamic>, OverlayEntry> _entries = {};

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    super.didPush(route, previousRoute);
    if (route is! ModalBottomSheetRoute) return;
    if (route.settings.name == kSelfFrostSheetRouteName) return;
    final overlay = navigator?.overlay;
    if (overlay == null) return;

    final entry = OverlayEntry(builder: (_) => const _SheetBackdropFrost());
    _entries[route] = entry;
    _insert(route, entry, overlay, 0);
  }

  /// The route's own entries are in the overlay by now, but retry for a few
  /// frames in case a push lands before the sheet's entries are mounted.
  void _insert(
    Route<dynamic> route,
    OverlayEntry entry,
    OverlayState overlay,
    int attempt,
  ) {
    if (_entries[route] != entry) return;
    final below =
        route.overlayEntries.isEmpty ? null : route.overlayEntries.first;
    if (below == null) {
      overlay.insert(entry);
      return;
    }
    if (below.mounted) {
      overlay.insert(entry, below: below);
      return;
    }
    if (attempt >= 4) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _insert(route, entry, overlay, attempt + 1);
    });
  }

  void _remove(Route<dynamic> route) {
    final entry = _entries.remove(route);
    if (entry != null && entry.mounted) entry.remove();
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    super.didPop(route, previousRoute);
    _remove(route);
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    super.didRemove(route, previousRoute);
    _remove(route);
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    super.didReplace(newRoute: newRoute, oldRoute: oldRoute);
    if (oldRoute != null) _remove(oldRoute);
  }
}

/// Full screen frosted glass. It only blurs: the page keeps its own colours, so
/// the sheet above it still looks lit from above.
///
/// The frost is dropped while the app is not in the foreground. A system
/// permission dialog pauses the app, and leaving the blur up made the whole
/// screen look blurred behind that dialog.
class _SheetBackdropFrost extends ConsumerStatefulWidget {
  const _SheetBackdropFrost();

  @override
  ConsumerState<_SheetBackdropFrost> createState() =>
      _SheetBackdropFrostState();
}

class _SheetBackdropFrostState extends ConsumerState<_SheetBackdropFrost>
    with WidgetsBindingObserver {
  bool _resumed = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final state = WidgetsBinding.instance.lifecycleState;
    _resumed = state == null || state == AppLifecycleState.resumed;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final resumed = state == AppLifecycleState.resumed;
    if (resumed != _resumed && mounted) {
      setState(() => _resumed = resumed);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_resumed) return const SizedBox.shrink();
    final blurOff = ref.watch(glassDebugBlurOffProvider);
    final reduceTransparency = MediaQuery.of(context).highContrast;
    if (blurOff || reduceTransparency) return const SizedBox.shrink();

    final animate = !MediaQuery.disableAnimationsOf(context);
    return IgnorePointer(
      child: ClipRect(
        child: TweenAnimationBuilder<double>(
          tween: Tween<double>(begin: 0, end: 1),
          duration: animate ? const Duration(milliseconds: 200) : Duration.zero,
          curve: Curves.easeOut,
          builder: (context, t, _) {
            if (t <= 0) return const SizedBox.expand();
            return BackdropFilter(
              filter: ImageFilter.blur(
                sigmaX: kSheetBackdropBlur * t,
                sigmaY: kSheetBackdropBlur * t,
              ),
              child: ColoredBox(color: Colors.white.withValues(alpha: 0.02 * t)),
            );
          },
        ),
      ),
    );
  }
}
