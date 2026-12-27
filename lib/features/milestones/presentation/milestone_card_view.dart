import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/common_widgets.dart';
import '../../trips/domain/track_point.dart';
import '../../trips/presentation/widgets/route_preview.dart';
import '../domain/milestone_card.dart';

/// The app's one dark surface, for something worth showing to others: a trip
/// or a week in a few figures, with the route drawn beside them if there is
/// one.
class MilestoneCardView extends StatelessWidget {
  const MilestoneCardView({super.key, required this.card, this.route = const []});
  final MilestoneCard card;
  final List<TrackPoint> route;

  static const quiet = Color(0xFFAFC4B4);

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final mode = card.mode;
    final facts = [
      (Fmt.duration(card.duration), 'Travel time'),
      if (mode != null) (mode.label, 'Mode'),
      if (card.savedMoney) (Fmt.rupees(card.moneySavedInr), 'Money saved'),
      if (card.ecoPoints > 0) (Fmt.count(card.ecoPoints), 'Eco points'),
    ];
    final large = MediaQuery.textScalerOf(context).scale(10) > 13;

    return Material(
      color: AppColors.accentDeep,
      borderRadius: BorderRadius.circular(Gaps.radius),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(Gaps.page, Gaps.page, Gaps.page, Gaps.s),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(card.period, style: text.bodySmall?.copyWith(color: quiet)),
                const SizedBox(height: Gaps.xs),
                Text(card.title, style: text.titleLarge?.copyWith(color: AppColors.surface)),
                const SizedBox(height: Gaps.l),
                FitText(Fmt.km(card.distanceKm), style: text.displaySmall?.copyWith(color: AppColors.surface)),
              ]),
            ),
            if (RouteShape.canDraw(route))
              SizedBox(
                width: 104,
                height: 112,
                child: RouteShape(
                  route: route,
                  color: AppColors.surface,
                  startColor: AppColors.gold,
                  strokeWidth: 2.6,
                ),
              ),
          ]),
          const SizedBox(height: Gaps.l),
          for (var i = 0; i < facts.length; i += large ? 1 : 2) ...[
            if (i > 0) const SizedBox(height: Gaps.m),
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              for (var c = i; c < i + (large ? 1 : 2); c++)
                Expanded(child: c < facts.length ? _Fact(facts[c].$1, facts[c].$2) : const SizedBox.shrink()),
            ]),
          ],
          const SizedBox(height: Gaps.s),
          Row(children: [
            Expanded(child: Text('FlowAtlas', style: text.labelMedium?.copyWith(color: quiet))),
            TextButton.icon(
              style: TextButton.styleFrom(foregroundColor: AppColors.surface, padding: EdgeInsets.zero),
              onPressed: () => SharePlus.instance.share(ShareParams(text: card.shareText)),
              icon: const Icon(Icons.ios_share_rounded, size: 18),
              label: const Text('Share'),
            ),
          ]),
        ]),
      ),
    );
  }
}

class _Fact extends StatelessWidget {
  const _Fact(this.value, this.label);
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(value, style: text.titleMedium?.copyWith(color: AppColors.surface, fontFeatures: AppTheme.figures)),
      Text(label, style: text.bodySmall?.copyWith(color: MilestoneCardView.quiet)),
    ]);
  }
}
