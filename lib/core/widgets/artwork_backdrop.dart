import 'package:flutter/material.dart';
import 'package:soundwave/core/services/artwork_palette_service.dart';

/// Soft coloured light taken from the current cover art, painted behind the
/// player content.
///
/// The light is intentionally faint: it should make the player feel like it
/// belongs to the song without hurting the contrast of white text. When the
/// cover cannot be read, nothing is drawn and the normal theme background
/// shows through.
class ArtworkBackdrop extends StatefulWidget {
  final String? artworkPath;

  /// Android MediaStore ids, used when the cover widget shows the device
  /// artwork instead of a file or URL.
  final int? songId;
  final int? albumId;
  final bool enabled;
  final double strength;

  const ArtworkBackdrop({
    super.key,
    required this.artworkPath,
    this.songId,
    this.albumId,
    this.enabled = true,
    this.strength = 1.0,
  });

  @override
  State<ArtworkBackdrop> createState() => _ArtworkBackdropState();
}

class _ArtworkBackdropState extends State<ArtworkBackdrop> {
  /// The cover is read only after the player has shown it, so the first look
  /// can miss. A few short retries pick the colour up as soon as the cover
  /// arrives, still without a second download.
  static const int _maxAttempts = 6;
  static const Duration _retryGap = Duration(milliseconds: 400);

  ArtworkPalette? _palette;
  int _attempt = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant ArtworkBackdrop oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.artworkPath != widget.artworkPath ||
        oldWidget.songId != widget.songId ||
        oldWidget.albumId != widget.albumId ||
        oldWidget.enabled != widget.enabled) {
      _attempt = 0;
      _load();
    }
  }

  bool _isNetworkPath(String? path) =>
      path != null &&
      (path.startsWith('http://') || path.startsWith('https://'));

  Future<void> _load() async {
    final path = widget.artworkPath;
    final songId = widget.songId;
    final albumId = widget.albumId;
    final hasDeviceArt = songId != null || albumId != null;
    if (!widget.enabled ||
        ((path == null || path.isEmpty) && !hasDeviceArt)) {
      if (_palette != null) setState(() => _palette = null);
      return;
    }
    _attempt++;

    ArtworkPalette? palette;
    if (path != null && path.isNotEmpty) {
      palette = await ArtworkPaletteService.load(path);
    }
    palette ??= await ArtworkPaletteService.loadFromDeviceArtwork(
      songId: songId,
      albumId: albumId,
    );

    if (!mounted ||
        widget.artworkPath != path ||
        widget.songId != songId ||
        widget.albumId != albumId) {
      return;
    }
    if (palette != null) {
      _attempt = 0;
      if (palette != _palette) setState(() => _palette = palette);
      return;
    }
    if ((_isNetworkPath(path) || hasDeviceArt) && _attempt < _maxAttempts) {
      await Future<void>.delayed(_retryGap);
      if (!mounted || widget.artworkPath != path) return;
      await _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = _palette;
    if (palette == null) return const SizedBox.shrink();

    final strength = widget.strength.clamp(0.0, 1.5);

    return IgnorePointer(
      child: Stack(
        fit: StackFit.expand,
        children: [
          // Main wash: sits behind the cover art, echoing its colour.
          AnimatedContainer(
            duration: const Duration(milliseconds: 650),
            curve: Curves.easeOutCubic,
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: const Alignment(0, -0.5),
                radius: 0.95,
                colors: [
                  palette.primary.withValues(alpha: 0.30 * strength),
                  palette.primary.withValues(alpha: 0.10 * strength),
                  Colors.transparent,
                ],
                stops: const [0.0, 0.45, 1.0],
              ),
            ),
          ),
          // Second light low on the screen, in the paired hue, so the bottom
          // controls do not sit on flat black.
          Align(
            alignment: Alignment.bottomCenter,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 650),
              curve: Curves.easeOutCubic,
              height: 320,
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: Alignment.bottomCenter,
                  radius: 0.85,
                  colors: [
                    palette.secondary.withValues(alpha: 0.20 * strength),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
