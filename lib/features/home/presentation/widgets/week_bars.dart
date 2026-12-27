import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/formatters.dart';

/// Distance on each day of this week, Monday first.
class WeekBars extends StatelessWidget {
  const WeekBars({super.key, required this.km, required this.today});

  /// Seven distances.
  final List<double> km;

  /// 0 for Monday.
  final int today;

  static const _letters = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];
  static const _names = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final most = km.fold(0.0, (a, b) => b > a ? b : a);
    return Semantics(
      label: [for (var i = 0; i <= today; i++) '${_names[i]} ${Fmt.km(km[i])}'].join(', '),
      excludeSemantics: true,
      child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        for (var i = 0; i < 7; i++) ...[
          if (i > 0) const SizedBox(width: Gaps.s),
          Expanded(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  km[i] < 0.05 ? '' : km[i] < 10 ? km[i].toStringAsFixed(1) : '${km[i].round()}',
                  style: text.labelSmall?.copyWith(
                    fontFeatures: AppTheme.figures,
                    color: i == today ? AppColors.accent : AppColors.muted,
                  ),
                ),
              ),
              const SizedBox(height: Gaps.xs),
              TweenAnimationBuilder<double>(
                tween: Tween(end: most == 0 ? 0 : km[i] / most),
                duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : Motion.slow,
                curve: Motion.curve,
                builder: (_, v, _) => Container(
                  height: 4 + 60 * v,
                  decoration: BoxDecoration(
                    color: i > today
                        ? AppColors.well
                        : i == today
                            ? AppColors.accent
                            : const Color(0xFFB9CDBD),
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
              const SizedBox(height: Gaps.s),
              Text(
                _letters[i],
                style: text.labelSmall?.copyWith(
                  color: i == today ? AppColors.ink : AppColors.muted,
                  fontWeight: i == today ? FontWeight.w600 : FontWeight.w500,
                ),
              ),
            ]),
          ),
        ],
      ]),
    );
  }
}
