import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/common_widgets.dart';
import '../providers/tracking_providers.dart';
import '../services/trip_detection_engine.dart';
import 'widgets/live_trip.dart';
import 'widgets/route_map.dart';

/// The trip being recorded, on a map that can be moved. It follows along until
/// the person moves it, and closes into a note when the trip ends.
class LiveTripScreen extends ConsumerWidget {
  const LiveTripScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final travelling = ref.watch(trackingProvider.select((t) => t.phase == TrackingPhase.travelling));
    if (!travelling) {
      return Scaffold(
        appBar: AppBar(),
        body: EmptyState(
          icon: Icons.flag_outlined,
          title: 'You have arrived',
          message: 'Your trip is in the diary.',
          action: OutlinedButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Back')),
        ),
      );
    }
    return Scaffold(
      backgroundColor: AppColors.surface,
      body: Column(children: [
        Expanded(
          child: Stack(children: [
            const LiveTripMap(interactive: true),
            Positioned(
              left: Gaps.l,
              top: MediaQuery.paddingOf(context).top + Gaps.s,
              child: MapButton(
                icon: Icons.arrow_back_rounded,
                tooltip: 'Back',
                onPressed: () => Navigator.of(context).pop(),
              ),
            ),
          ]),
        ),
        const Divider(),
        const SafeArea(
          top: false,
          child: ReadableWidth(child: Padding(padding: EdgeInsets.all(Gaps.page), child: LiveTripFigures())),
        ),
      ]),
    );
  }
}
