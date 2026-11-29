import 'package:flutter/material.dart';
import 'package:soundwave/app/theme/app_colors.dart';
import 'package:soundwave/app/theme/theme_model.dart';

/// Surface used by every three-dot menu: a slightly lifted theme colour with an
/// accent border and a soft shadow, instead of a flat opaque box.
PopupMenuThemeData premiumPopupMenuTheme(AppThemeType theme) {
  return PopupMenuThemeData(
    color: Color.lerp(theme.secondaryBackground, theme.primaryBackground, 0.45),
    elevation: 14,
    shadowColor: theme.primaryAccent.withValues(alpha: 0.3),
    surfaceTintColor: Colors.transparent,
    textStyle: const TextStyle(
      color: Colors.white,
      fontSize: 13,
      fontWeight: FontWeight.w600,
    ),
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(18),
      side: BorderSide(color: theme.highlightColor.withValues(alpha: 0.26)),
    ),
  );
}

/// One row inside a three-dot menu: gradient icon badge, bold label, optional
/// quiet second line. [danger] paints the badge and label red for actions like
/// Delete, so the destructive entry never looks like the others.
PopupMenuItem<String> premiumMenuItem({
  required AppThemeType theme,
  required String value,
  required IconData icon,
  required String label,
  String? subtitle,
  bool danger = false,
  Color? accent,
}) {
  final tone = danger ? const Color(0xFFFF6B81) : (accent ?? theme.primaryAccent);

  return PopupMenuItem<String>(
    value: value,
    height: subtitle == null ? 46 : 56,
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
    child: Row(
      children: [
        Container(
          width: 30,
          height: 30,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                tone.withValues(alpha: 0.9),
                tone.withValues(alpha: 0.42),
              ],
            ),
            borderRadius: BorderRadius.circular(10),
            boxShadow: [
              BoxShadow(
                color: tone.withValues(alpha: 0.28),
                blurRadius: 9,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Icon(icon, size: 16, color: theme.onPrimaryAccent),
        ),
        const SizedBox(width: 11),
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: danger ? tone : Colors.white,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (subtitle != null) ...[
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppColors.textMuted,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    ),
  );
}

/// Thin gradient hairline that separates groups inside a menu.
PopupMenuEntry<String> premiumMenuHairline(AppThemeType theme) {
  return PopupMenuItem<String>(
    enabled: false,
    height: 2,
    padding: EdgeInsets.zero,
    child: Container(
      height: 1,
      margin: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            theme.primaryAccent.withValues(alpha: 0.4),
            theme.highlightColor.withValues(alpha: 0.12),
            Colors.transparent,
          ],
        ),
      ),
    ),
  );
}
