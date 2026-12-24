import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';

enum AppButtonVariant { primary, secondary, danger }

/// Full-width button with a built-in loading state.
///
/// While [isLoading] is true the button is disabled and shows a spinner,
/// so a form cannot be submitted twice.
class AppButton extends StatelessWidget {
  const AppButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.isLoading = false,
    this.variant = AppButtonVariant.primary,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool isLoading;
  final AppButtonVariant variant;

  @override
  Widget build(BuildContext context) {
    final onTap = isLoading ? null : onPressed;
    final child = isLoading
        ? const SizedBox(
            height: 22,
            width: 22,
            child: CircularProgressIndicator(strokeWidth: 2.5),
          )
        : Text(label);

    switch (variant) {
      case AppButtonVariant.secondary:
        return icon == null || isLoading
            ? OutlinedButton(onPressed: onTap, child: child)
            : OutlinedButton.icon(onPressed: onTap, icon: Icon(icon), label: child);
      case AppButtonVariant.primary:
      case AppButtonVariant.danger:
        final style = variant == AppButtonVariant.danger
            ? FilledButton.styleFrom(backgroundColor: AppColors.danger)
            : null;
        return icon == null || isLoading
            ? FilledButton(onPressed: onTap, style: style, child: child)
            : FilledButton.icon(onPressed: onTap, style: style, icon: Icon(icon), label: child);
    }
  }
}
