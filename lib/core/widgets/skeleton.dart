import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import 'panel.dart';

/// The outline of what is about to appear, breathing slowly. Still for people
/// who have asked their phone for less motion.
class Skeleton extends StatefulWidget {
  const Skeleton({super.key, required this.child});
  final Widget child;

  @override
  State<Skeleton> createState() => _SkeletonState();
}

class _SkeletonState extends State<Skeleton> with SingleTickerProviderStateMixin {
  late final _breath = AnimationController(vsync: this, duration: const Duration(milliseconds: 900), value: 1, lowerBound: 0.45);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _breath.value = 1;
    } else if (!_breath.isAnimating) {
      _breath.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _breath.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      Semantics(label: 'Loading', child: ExcludeSemantics(child: FadeTransition(opacity: _breath, child: widget.child)));
}

class SkeletonBlock extends StatelessWidget {
  const SkeletonBlock({super.key, this.width, this.height = 14, this.radius = 6});
  final double? width;
  final double height;
  final double radius;

  @override
  Widget build(BuildContext context) => Container(
        width: width,
        height: height,
        decoration: BoxDecoration(color: AppColors.line, borderRadius: BorderRadius.circular(radius)),
      );
}

/// A list of trips that is still being read.
class TripListSkeleton extends StatelessWidget {
  const TripListSkeleton({super.key, this.rows = 4});
  final int rows;

  @override
  Widget build(BuildContext context) => Skeleton(
        child: PanelList(inset: 76, children: [
          for (var i = 0; i < rows; i++)
            Padding(
              padding: const EdgeInsets.all(Gaps.l),
              child: Row(children: [
                const SkeletonBlock(width: 48, height: 48, radius: Gaps.radiusSmall),
                const SizedBox(width: Gaps.m),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    FractionallySizedBox(widthFactor: i.isEven ? 0.8 : 0.6, child: const SkeletonBlock()),
                    const SizedBox(height: Gaps.s),
                    FractionallySizedBox(widthFactor: i.isEven ? 0.5 : 0.65, child: const SkeletonBlock(height: 11)),
                  ]),
                ),
                const SizedBox(width: Gaps.xl),
                const SkeletonBlock(width: 36),
              ]),
            ),
        ]),
      );
}
