import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/panel.dart';

/// Something worth knowing today: a road alert, a reminder or a tip.
class Notice extends StatelessWidget {
  const Notice({super.key, required this.icon, required this.title, required this.message, this.urgent = false, this.action});
  final IconData icon;
  final String title;
  final String message;
  final bool urgent;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Panel(
      color: urgent ? AppColors.warningSoft : null,
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icon, size: 22, color: urgent ? AppColors.warningText : AppColors.muted),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: text.titleMedium),
            const SizedBox(height: 2),
            Text(message, style: text.bodySmall),
            ?action,
          ]),
        ),
      ]),
    );
  }
}
