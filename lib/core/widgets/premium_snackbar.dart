import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:soundwave/shared/providers/theme_provider.dart';

/// Tone of a toast. When a call site does not say, the message itself is read
/// so "Downloaded" lands green and "Could not open…" lands red without anyone
/// having to touch the caller.
enum PremiumToastKind { info, success, warning, error }

/// Drop-in replacement for [SnackBar].
///
/// Every call site in the app was passing the same flat colour, so the visual
/// work lives here instead: a glass card that follows the active theme, a
/// gradient icon badge, an accent hairline along the top and a soft glow. The
/// constructor accepts the arguments the old call sites use (`backgroundColor`,
/// `behavior`, `shape`, `action`, …) and ignores the ones that only described
/// the old surface, which keeps the swap mechanical.
class PremiumSnackBar extends SnackBar {
  PremiumSnackBar({
    required Widget content,
    PremiumToastKind? kind,
    IconData? icon,
    Color? backgroundColor,
    SnackBarBehavior? behavior,
    ShapeBorder? shape,
    double? elevation,
    EdgeInsetsGeometry? margin,
    EdgeInsetsGeometry? padding,
    double? width,
    Duration duration = const Duration(seconds: 3),
    SnackBarAction? action,
    VoidCallback? onVisible,
    DismissDirection? dismissDirection,
    bool? showCloseIcon,
    Color? closeIconColor,
  }) : super(
          content: _PremiumToastBody(
            content: content,
            kind: kind,
            icon: icon,
            action: action,
          ),
          backgroundColor: Colors.transparent,
          elevation: 0,
          behavior: SnackBarBehavior.floating,
          margin: const EdgeInsets.fromLTRB(14, 0, 14, 14),
          padding: EdgeInsets.zero,
          duration: duration,
          dismissDirection: dismissDirection ?? DismissDirection.down,
        );
}

/// Shows one premium toast, replacing whatever is already on screen.
void showPremiumToast(
  BuildContext context,
  String message, {
  PremiumToastKind kind = PremiumToastKind.info,
  IconData? icon,
  Duration duration = const Duration(seconds: 3),
}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      PremiumSnackBar(
        content: Text(message),
        kind: kind,
        icon: icon,
        duration: duration,
      ),
    );
}

class _PremiumToastBody extends ConsumerWidget {
  final Widget content;
  final PremiumToastKind? kind;
  final IconData? icon;
  final SnackBarAction? action;

  const _PremiumToastBody({
    required this.content,
    this.kind,
    this.icon,
    this.action,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = ref.watch(themeProvider);
    final text = _plainText(content);
    final resolvedKind = kind ?? _inferKind(text);

    final tone = switch (resolvedKind) {
      PremiumToastKind.success => theme.highlightColor,
      PremiumToastKind.warning => theme.secondaryAccent,
      PremiumToastKind.error => const Color(0xFFFF6B81),
      PremiumToastKind.info => theme.primaryAccent,
    };

    final badgeIcon = icon ??
        switch (resolvedKind) {
          PremiumToastKind.success => Icons.check_circle_rounded,
          PremiumToastKind.warning => Icons.info_rounded,
          PremiumToastKind.error => Icons.error_rounded,
          PremiumToastKind.info => Icons.graphic_eq_rounded,
        };

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.lerp(theme.secondaryBackground, tone, 0.18)!,
            Color.lerp(theme.secondaryBackground, theme.primaryBackground, 0.6)!,
          ],
        ),
        border: Border.all(color: tone.withValues(alpha: 0.42)),
        boxShadow: [
          BoxShadow(
            color: tone.withValues(alpha: 0.24),
            blurRadius: 22,
            offset: const Offset(0, 10),
          ),
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.32),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: Stack(
          children: [
            // Accent hairline along the top edge.
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: 2,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      tone,
                      theme.highlightColor.withValues(alpha: 0.35),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(11, 11, 12, 11),
              child: Row(
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [tone, tone.withValues(alpha: 0.55)],
                      ),
                      borderRadius: BorderRadius.circular(11),
                      boxShadow: [
                        BoxShadow(
                          color: tone.withValues(alpha: 0.4),
                          blurRadius: 12,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Icon(badgeIcon, size: 18, color: theme.onPrimaryAccent),
                  ),
                  const SizedBox(width: 11),
                  Expanded(
                    child: DefaultTextStyle(
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12.8,
                        fontWeight: FontWeight.w600,
                        height: 1.3,
                      ),
                      child: content,
                    ),
                  ),
                  if (action != null) ...[
                    const SizedBox(width: 6),
                    action!,
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

String _plainText(Widget widget) {
  if (widget is Text) {
    return widget.data ?? widget.textSpan?.toPlainText() ?? '';
  }
  return '';
}

PremiumToastKind _inferKind(String message) {
  final text = message.toLowerCase();
  if (RegExp(r'fail|error|could not|couldn|unable|not available|ऐकता आलं नाही')
      .hasMatch(text)) {
    return PremiumToastKind.error;
  }
  if (RegExp(r'delet|remov|clear|cancel|no saved').hasMatch(text)) {
    return PremiumToastKind.warning;
  }
  if (RegExp(r'add|sav|download|success|updated|creat|linked|generat|shar')
      .hasMatch(text)) {
    return PremiumToastKind.success;
  }
  return PremiumToastKind.info;
}
