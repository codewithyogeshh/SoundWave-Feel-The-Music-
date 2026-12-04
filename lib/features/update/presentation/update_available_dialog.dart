import 'package:flutter/material.dart';
import 'package:soundwave/core/widgets/premium_progress_bar.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:soundwave/core/widgets/premium_snackbar.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:soundwave/app/theme/text_styles.dart';
import 'package:soundwave/core/widgets/premium_dialog.dart';
import 'package:soundwave/features/update/services/apk_installer.dart';
import 'package:soundwave/features/update/services/update_service.dart';
import 'package:soundwave/shared/providers/theme_provider.dart';

/// Shown when a newer release than the installed APK exists.
///
/// "Update now" downloads the new APK inside the app and opens the Android
/// installer, which upgrades SoundWave in place — nothing to uninstall.
class UpdateAvailableDialog extends ConsumerStatefulWidget {
  const UpdateAvailableDialog({super.key, required this.info});

  final UpdateInfo info;

  static Future<void> show(BuildContext context, UpdateInfo info) {
    return showDialog<void>(
      context: context,
      builder: (_) => UpdateAvailableDialog(info: info),
    );
  }

  @override
  ConsumerState<UpdateAvailableDialog> createState() =>
      _UpdateAvailableDialogState();
}

class _UpdateAvailableDialogState extends ConsumerState<UpdateAvailableDialog> {
  bool _downloading = false;
  double _progress = 0;
  String? _message;

  Future<void> _startUpdate() async {
    if (_downloading) return;

    setState(() {
      _downloading = true;
      _progress = 0;
      _message = null;
    });

    try {
      final apk = await ApkInstaller.download(
        widget.info.downloadUrl,
        widget.info.version,
        onProgress: (value) {
          if (mounted) setState(() => _progress = value);
        },
      );

      final opened = await ApkInstaller.install(apk);
      if (!mounted) return;

      if (opened) {
        Navigator.pop(context);
        return;
      }

      setState(() {
        _downloading = false;
        _message =
            'Allow "Install unknown apps" for SoundWave, then tap Update now '
            'again.';
      });
    } catch (error) {
      debugPrint('UpdateAvailableDialog: $error');
      if (!mounted) return;
      setState(() {
        _downloading = false;
        _message = _updateErrorMessage(error);
      });
    }
  }

  /// Failures raised by [ApkInstaller] are already written for the user ("Not
  /// enough free space for this download"), so they are shown as they are and
  /// only unexpected errors fall back to the generic retry advice.
  static String _updateErrorMessage(Object error) {
    const prefix = 'Exception: ';
    final text = error.toString();
    if (text.startsWith(prefix)) {
      final message = text.substring(prefix.length).trim();
      if (message.isNotEmpty && message.length <= 120) return message;
    }
    return 'Could not download the update. Check your internet connection and '
        'try again.';
  }

  Future<void> _openInBrowser() async {
    try {
      final opened = await launchUrl(
        Uri.parse(widget.info.downloadUrl),
        mode: LaunchMode.externalApplication,
      );
      if (!opened && mounted) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          PremiumSnackBar(content: Text('Could not open the download link.')),
        );
      }
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        PremiumSnackBar(content: Text('Could not open the download link.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final activeTheme = ref.watch(themeProvider);

    return PremiumDialog(
      theme: activeTheme,
      icon: Icons.system_update_rounded,
      title: 'Update available',
      subtitle: 'SoundWave v${widget.info.version}',
      actions: [
        premiumDialogGhostButton(
          label: 'Later',
          onPressed: _downloading ? null : () => Navigator.pop(context),
        ),
        premiumDialogPrimaryButton(
          theme: activeTheme,
          label: 'Update now',
          icon: Icons.download_rounded,
          onPressed: _downloading ? null : _startUpdate,
        ),
      ],
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'SoundWave v${widget.info.version} is out. You are on '
            'v${widget.info.currentVersion}.',
            style: AppTextStyles.subtitle.copyWith(height: 1.4),
          ),
          const SizedBox(height: 12),
          if (_downloading) ...[
            PremiumProgressBar(
              value: _progress > 0 ? _progress : null,
              minHeight: 6,
              backgroundColor: Colors.white24,
            ),
            const SizedBox(height: 10),
            Text(
              'Downloading update… ${(_progress * 100).round()}%',
              style: AppTextStyles.subtitle.copyWith(fontSize: 12),
            ),
          ] else ...[
            Text(
              'Tap Update now and SoundWave installs the new version by itself '
              '— your songs, playlists and settings stay exactly as they are.',
              style: AppTextStyles.subtitle.copyWith(
                fontSize: 12,
                height: 1.45,
              ),
            ),
            if (_message != null) ...[
              const SizedBox(height: 10),
              Text(
                _message!,
                style: AppTextStyles.subtitle.copyWith(
                  fontSize: 12,
                  height: 1.45,
                  color: activeTheme.primaryAccent,
                ),
              ),
            ],
            const SizedBox(height: 6),
            premiumDialogGhostButton(
              label: 'Open in browser',
              onPressed: _openInBrowser,
            ),
          ],
        ],
      ),
    );
  }
}

