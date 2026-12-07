import 'package:flutter/material.dart';
import 'package:soundwave/app/theme/app_colors.dart';
import 'package:soundwave/app/theme/theme_model.dart';

/// Background used by every player bottom sheet: the theme's own colour, warmed
/// at the top with the accent so the sheet feels lit from above. Liquid Glass
/// swaps the opaque fill for a near-clear white pane, so the page stays visible
/// through the sheet like the rest of the app's glass surfaces.
BoxDecoration premiumSheetDecoration(AppThemeType theme, {double radius = 30}) {
  if (theme == AppThemeType.liquidGlass) {
    return BoxDecoration(
      borderRadius: BorderRadius.vertical(top: Radius.circular(radius)),
      gradient: LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        stops: const [0.0, 0.5, 1.0],
        colors: [
          Colors.white.withValues(alpha: 0.20),
          const Color(0x1A0A1628),
          const Color(0x2E0A1628),
        ],
      ),
      border: Border.all(color: Colors.white.withValues(alpha: 0.30)),
    );
  }
  return BoxDecoration(
    borderRadius: BorderRadius.vertical(top: Radius.circular(radius)),
    gradient: LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      stops: const [0.0, 0.45, 1.0],
      colors: [
        Color.lerp(theme.secondaryBackground, theme.primaryAccent, 0.12)!,
        theme.secondaryBackground,
        theme.primaryBackground,
      ],
    ),
    border: Border.all(
      color: theme.highlightColor.withValues(alpha: 0.22),
    ),
  );
}

/// The little gradient grip at the top of a sheet.
class PremiumSheetHandle extends StatelessWidget {
  final AppThemeType theme;

  const PremiumSheetHandle({super.key, required this.theme});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        width: 46,
        height: 4,
        margin: const EdgeInsets.only(top: 10, bottom: 14),
        decoration: BoxDecoration(
          gradient: theme.primaryGradient,
          borderRadius: BorderRadius.circular(2),
          boxShadow: [
            BoxShadow(
              color: theme.primaryAccent.withValues(alpha: 0.55),
              blurRadius: 10,
            ),
          ],
        ),
      ),
    );
  }
}

/// Title block of a sheet: gradient badge, gradient title and one quiet line of
/// context underneath.
class PremiumSheetHeader extends StatelessWidget {
  final AppThemeType theme;
  final IconData icon;
  final String title;
  final String? subtitle;
  final Widget? trailing;

  const PremiumSheetHeader({
    super.key,
    required this.theme,
    required this.icon,
    required this.title,
    this.subtitle,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                theme.primaryAccent,
                theme.primaryAccent.withValues(alpha: 0.6),
              ],
            ),
            borderRadius: BorderRadius.circular(14),
            boxShadow: [
              BoxShadow(
                color: theme.primaryAccent.withValues(alpha: 0.35),
                blurRadius: 14,
                offset: const Offset(0, 5),
              ),
            ],
          ),
          child: Icon(icon, size: 21, color: theme.onPrimaryAccent),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              ShaderMask(
                shaderCallback: (rect) =>
                    theme.primaryGradient.createShader(rect),
                blendMode: BlendMode.srcIn,
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.3,
                    color: Colors.white,
                  ),
                ),
              ),
              if (subtitle != null) ...[
                const SizedBox(height: 3),
                Text(
                  subtitle!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textMuted,
                  ),
                ),
              ],
            ],
          ),
        ),
        if (trailing != null) ...[const SizedBox(width: 10), trailing!],
      ],
    );
  }
}

/// Thin gradient hairline that separates a sheet header from its content.
Widget premiumSheetDivider(AppThemeType theme) {
  return Container(
    height: 1,
    margin: const EdgeInsets.symmetric(vertical: 12),
    decoration: BoxDecoration(
      gradient: LinearGradient(
        colors: [
          theme.primaryAccent.withValues(alpha: 0.45),
          theme.highlightColor.withValues(alpha: 0.16),
          Colors.transparent,
        ],
      ),
    ),
  );
}

/// One tappable option inside a sheet: glass row with a gradient icon badge,
/// a title, a quiet second line and an optional trailing widget.
class PremiumSheetRow extends StatelessWidget {
  final AppThemeType theme;
  final IconData icon;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;
  final Color? accent;
  final bool selected;
  final bool showChevron;

  const PremiumSheetRow({
    super.key,
    required this.theme,
    required this.icon,
    required this.title,
    this.subtitle,
    this.trailing,
    this.onTap,
    this.accent,
    this.selected = false,
    this.showChevron = true,
  });

  @override
  Widget build(BuildContext context) {
    final color = accent ?? theme.primaryAccent;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Ink(
            decoration: BoxDecoration(
              color: selected
                  ? color.withValues(alpha: 0.16)
                  : AppColors.glassWhiteMedium,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: selected
                    ? color.withValues(alpha: 0.45)
                    : AppColors.glassBorderSubtle,
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
              child: Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          color.withValues(alpha: 0.9),
                          color.withValues(alpha: 0.45),
                        ],
                      ),
                      borderRadius: BorderRadius.circular(12),
                      boxShadow: [
                        BoxShadow(
                          color: color.withValues(alpha: 0.3),
                          blurRadius: 10,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Icon(icon, size: 18, color: theme.onPrimaryAccent),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        if (subtitle != null) ...[
                          const SizedBox(height: 2),
                          Text(
                            subtitle!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: AppColors.textMuted,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  trailing ??
                      (showChevron
                          ? const Icon(
                              Icons.chevron_right_rounded,
                              color: AppColors.textMuted,
                              size: 20,
                            )
                          : const SizedBox.shrink()),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Gradient pill used for single-choice options (speed, sleep timer, fade).
Widget premiumChoiceChip({
  required AppThemeType theme,
  required String label,
  required bool selected,
  required VoidCallback onTap,
  IconData? icon,
}) {
  return GestureDetector(
    onTap: onTap,
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
      decoration: BoxDecoration(
        gradient: selected ? theme.primaryGradient : null,
        color: selected ? null : AppColors.glassWhiteMedium,
        borderRadius: BorderRadius.circular(30),
        border: Border.all(
          color: selected
              ? theme.highlightColor.withValues(alpha: 0.55)
              : AppColors.glassBorderSubtle,
        ),
        boxShadow: selected
            ? [
                BoxShadow(
                  color: theme.primaryAccent.withValues(alpha: 0.35),
                  blurRadius: 14,
                  offset: const Offset(0, 5),
                ),
              ]
            : null,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(
              icon,
              size: 14,
              color: selected ? theme.onPrimaryGradient : AppColors.textMuted,
            ),
            const SizedBox(width: 5),
          ],
          Text(
            label,
            style: TextStyle(
              color: selected ? theme.onPrimaryGradient : Colors.white70,
              fontSize: 12.5,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    ),
  );
}

/// Small glass pill for counts, badges and inline actions inside a sheet.
class PremiumSheetPill extends StatelessWidget {
  final String label;
  final IconData? icon;
  final Color color;
  final VoidCallback? onTap;

  const PremiumSheetPill({
    super.key,
    required this.label,
    this.icon,
    required this.color,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final content = Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(30),
        border: Border.all(color: color.withValues(alpha: 0.34)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 13, color: color),
            const SizedBox(width: 5),
          ],
          Text(
            label,
            style: TextStyle(
              color: color,
              fontSize: 10.5,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
    if (onTap == null) return content;
    return InkWell(
      borderRadius: BorderRadius.circular(30),
      onTap: onTap,
      child: content,
    );
  }
}
