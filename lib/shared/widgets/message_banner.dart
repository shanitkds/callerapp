import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';

enum MessageBannerType { error, info }

/// An inline message box, e.g. an API error above a form.
class MessageBanner extends StatelessWidget {
  const MessageBanner({super.key, required this.message, this.type = MessageBannerType.error});

  final String message;
  final MessageBannerType type;

  @override
  Widget build(BuildContext context) {
    final color = type == MessageBannerType.error ? AppColors.danger : AppColors.info;
    final icon = type == MessageBannerType.error ? Icons.error_outline : Icons.info_outline;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.md - 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(
              message,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: color),
            ),
          ),
        ],
      ),
    );
  }
}
