import 'package:flutter/material.dart';

/// A compact, glassy accent pill used for secondary player and lyrics actions.
///
/// It keeps the lightweight feel of an outlined button but adds the gradient
/// fill, soft border and glow used by the rest of the premium UI.
class PremiumPillButton extends StatelessWidget {
  const PremiumPillButton({
    super.key,
    required this.label,
    required this.onPressed,
    required this.accent,
    this.icon,
    this.leading,
    this.fontSize = 13,
    this.iconSize = 17,
    this.padding = const EdgeInsets.symmetric(horizontal: 18, vertical: 7),
    this.radius = 30,
    this.expand = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final Color accent;
  final IconData? icon;
  final Widget? leading;
  final double fontSize;
  final double iconSize;
  final EdgeInsetsGeometry padding;
  final double radius;
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: enabled
              ? [
                  accent.withValues(alpha: 0.24),
                  accent.withValues(alpha: 0.06),
                ]
              : [
                  Colors.white.withValues(alpha: 0.06),
                  Colors.white.withValues(alpha: 0.02),
                ],
        ),
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(
          color: enabled
              ? accent.withValues(alpha: 0.55)
              : Colors.white.withValues(alpha: 0.1),
        ),
        boxShadow: enabled
            ? [
                BoxShadow(
                  color: accent.withValues(alpha: 0.2),
                  blurRadius: 16,
                  offset: const Offset(0, 5),
                ),
              ]
            : null,
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(radius),
          onTap: onPressed,
          child: Padding(
            padding: padding,
            child: Row(
              mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (leading != null) ...[
                  leading!,
                  const SizedBox(width: 7),
                ],
                if (icon != null) ...[
                  Icon(
                    icon,
                    size: iconSize,
                    color: enabled
                        ? accent
                        : Colors.white.withValues(alpha: 0.35),
                  ),
                  const SizedBox(width: 7),
                ],
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: enabled
                        ? Colors.white
                        : Colors.white.withValues(alpha: 0.35),
                    fontSize: fontSize,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.1,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
