import 'package:flutter/material.dart';

import '../core/theme/app_colors.dart';

enum AppButtonVariant { primary, secondary, outline, ghost, success }

class AppButton extends StatelessWidget {
  const AppButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.variant = AppButtonVariant.primary,
    this.loading = false,
    this.icon,
    this.expand = true,
  });

  final String label;
  final VoidCallback? onPressed;
  final AppButtonVariant variant;
  final bool loading;
  final Widget? icon;
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null && !loading;
    final (bg, fg, side) = switch (variant) {
      AppButtonVariant.primary => (
          AppColors.brandPurpleDark,
          Colors.white,
          null,
        ),
      AppButtonVariant.secondary => (
          AppColors.surfaceSecondary,
          AppColors.foreground,
          null,
        ),
      AppButtonVariant.outline => (
          Colors.transparent,
          AppColors.brandPurpleDark,
          const BorderSide(color: AppColors.brandPurpleDark, width: 2),
        ),
      AppButtonVariant.ghost => (
          Colors.transparent,
          AppColors.foreground,
          null,
        ),
      AppButtonVariant.success => (
          AppColors.successDark,
          Colors.white,
          null,
        ),
    };

    final Widget content = loading
        ? SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(strokeWidth: 2.5, color: fg),
          )
        : Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[icon!, const SizedBox(width: 8)],
              Flexible(
                child: Text(
                  label,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 16,
                    color: fg,
                  ),
                ),
              ),
            ],
          );

    return SizedBox(
      width: expand ? double.infinity : null,
      height: 48,
      child: FilledButton(
        onPressed: enabled ? onPressed : null,
        style: FilledButton.styleFrom(
          backgroundColor: bg,
          disabledBackgroundColor: bg.withValues(alpha: 0.5),
          foregroundColor: fg,
          side: side,
          shape: const StadiumBorder(),
          padding: const EdgeInsets.symmetric(horizontal: 24),
          elevation: 0,
        ),
        child: content,
      ),
    );
  }
}
