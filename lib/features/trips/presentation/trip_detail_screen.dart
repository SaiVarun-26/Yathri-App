import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/common_widgets.dart';
import '../../../core/widgets/panel.dart';
import '../../../core/widgets/sheet.dart';
import '../../fuel/domain/fuel_profile.dart';
import '../../fuel/providers/fuel_providers.dart';
import '../../milestones/domain/milestone_card.dart';
import '../../milestones/presentation/milestone_card_view.dart';
import '../../places/presentation/place_name_sheet.dart';
import '../../places/providers/places_providers.dart';
import '../../rewards/domain/rewards.dart';
import '../domain/transport_mode.dart';
import '../domain/trip.dart';
import '../domain/trip_segments.dart';
import '../providers/trip_providers.dart';
import 'mode_visuals.dart';
import 'widgets/mode_sheet.dart';
import 'widgets/route_map.dart';
import 'widgets/trip_row.dart';

/// One trip: its route on a map that can be moved, with the facts on a sheet
/// over it. On a wide screen the two sit side by side.
class TripDetailScreen extends ConsumerWidget {
  const TripDetailScreen({super.key, required this.tripId});
  final String tripId;

  static const _rest = 0.56;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final trip = ref.watch(tripByIdProvider(tripId));
    if (trip == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const EmptyState(
          icon: Icons.route_rounded,
          title: 'Trip not found',
          message: 'It may have been deleted.',
        ),
      );
    }

    final view = MediaQuery.sizeOf(context);
    final safe = MediaQuery.paddingOf(context);
    final wide = view.width >= 840;
    final back = Positioned(
      left: Gaps.l,
      top: safe.top + Gaps.s,
      child: MapButton(
        icon: Icons.arrow_back_rounded,
        tooltip: 'Back',
        onPressed: () => Navigator.of(context).pop(),
      ),
    );

    if (wide) {
      return Scaffold(
        body: Row(children: [
          SizedBox(
            width: 420,
            child: Material(
              color: AppColors.surface,
              child: SafeArea(
                right: false,
                child: ListView(padding: const EdgeInsets.fromLTRB(Gaps.page, Gaps.xl, Gaps.page, Gaps.xxl), children: [
                  _TripFacts(trip: trip),
                ]),
              ),
            ),
          ),
          Expanded(child: Stack(children: [_TripMap(trip: trip), back])),
        ]),
      );
    }

    return Scaffold(
      backgroundColor: AppColors.surface,
      body: Stack(children: [
        // Reaches a little under the sheet's round corners.
        Positioned.fill(
          child: _TripMap(
            trip: trip,
            padding: EdgeInsets.fromLTRB(40, safe.top + 64, 40, view.height * _rest + 16),
          ),
        ),
        back,
        DraggableScrollableSheet(
          initialChildSize: _rest,
          minChildSize: 0.28,
          maxChildSize: 1 - (safe.top + 64) / view.height,
          snap: true,
          snapSizes: const [_rest],
          builder: (context, scroll) => Material(
            color: AppColors.surface,
            shape: const RoundedRectangleBorder(
              side: BorderSide(color: AppColors.line),
              borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
            ),
            clipBehavior: Clip.antiAlias,
            child: ListView(
              controller: scroll,
              padding: EdgeInsets.fromLTRB(Gaps.page, 0, Gaps.page, safe.bottom + Gaps.xl),
              children: [
                Center(
                  child: Container(
                    width: 36,
                    height: 4,
                    margin: const EdgeInsets.symmetric(vertical: Gaps.m),
                    decoration: BoxDecoration(color: AppColors.line, borderRadius: BorderRadius.circular(2)),
                  ),
                ),
                ReadableWidth(child: _TripFacts(trip: trip)),
              ],
            ),
          ),
        ),
      ]),
    );
  }
}

class _TripMap extends StatefulWidget {
  const _TripMap({required this.trip, this.padding = const EdgeInsets.all(48)});
  final Trip trip;
  final EdgeInsets padding;

  @override
  State<_TripMap> createState() => _TripMapState();
}

class _TripMapState extends State<_TripMap> {
  // Kept, so correcting the trip does not draw the route again.
  late final _route = [for (final p in widget.trip.route) LatLng(p.lat, p.lng)];

  @override
  Widget build(BuildContext context) {
    if (_route.length >= 2) return RouteMap(route: _route, padding: widget.padding);
    return ColoredBox(
      color: AppColors.well,
      child: Padding(
        padding: widget.padding,
        child: Center(
          child: Text(
            'The route of this trip is not on this phone. Routes are never backed up.',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
      ),
    );
  }
}

class _TripFacts extends ConsumerWidget {
  const _TripFacts({required this.trip});
  final Trip trip;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    final namer = ref.watch(placeNamerProvider);
    final profile = ref.watch(fuelProfileValueProvider);
    final cost = FuelCalculator.tripCost(trip, profile);
    final points = RewardsEngine.pointsForTrip(trip);
    final segments = TripSegments.of(trip);

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Semantics(header: true, child: Text(tripTitle(trip, namer), style: text.headlineSmall)),
      const SizedBox(height: Gaps.xs),
      Text(
        '${Fmt.dayHeading(trip.startTime, DateTime.now())}, ${Fmt.time(trip.startTime)} – ${Fmt.time(trip.endTime)}',
        style: text.bodyMedium?.copyWith(color: AppColors.muted, fontFeatures: AppTheme.figures),
      ),
      const SizedBox(height: Gaps.xl),
      FigureGrid(columns: 3, figures: [
        (Fmt.km(trip.distanceKm), 'Distance'),
        (Fmt.duration(trip.duration), 'Duration'),
        (trip.mode == TransportMode.unknown ? '–' : cost < 1 ? 'Free' : Fmt.rupees(cost), 'Estimated cost'),
      ]),
      const SizedBox(height: Gaps.xl),
      PanelList(inset: PanelRow.iconInset, children: [
        PanelRow(
          icon: trip.mode.icon,
          title: trip.modeText,
          subtitle: trip.modeIsUncertain
              ? 'FlowAtlas is not sure. Tap to choose.'
              : trip.userCorrectedMode
                  ? 'Confirmed by you'
                  : 'Tap if this is wrong',
          trailing: trip.modeIsUncertain ? const Tag.warning('Check') : null,
          chevron: !trip.modeIsUncertain,
          onTap: () => showModeSheet(context, ref, trip),
        ),
        PanelRow(
          icon: Icons.trip_origin_rounded,
          title: namer.name(trip.originZone),
          subtitle: 'From',
          trailing: const Icon(Icons.edit_outlined, size: 18, color: AppColors.faint),
          onTap: () => showPlaceNameSheet(context, ref, trip.originZone),
        ),
        PanelRow(
          icon: Icons.place_outlined,
          title: namer.name(trip.destinationZone),
          subtitle: 'To',
          trailing: const Icon(Icons.edit_outlined, size: 18, color: AppColors.faint),
          onTap: () => showPlaceNameSheet(context, ref, trip.destinationZone),
        ),
      ]),
      const SectionHeader('Details'),
      PanelList(children: [
        PanelRow(title: 'Average speed', value: Fmt.kmh(trip.avgSpeedKmh)),
        PanelRow(title: 'Top speed', value: Fmt.kmh(trip.maxSpeedKmh)),
        // Only trips cleaner than a car save anything.
        if (points > 0) ...[
          PanelRow(title: 'CO₂ saved', value: '${(trip.co2SavedGrams / 1000).toStringAsFixed(1)} kg'),
          PanelRow(title: 'Eco points', subtitle: 'For polluting less than a car would have', value: '$points'),
        ],
        PanelRow(
          title: 'Shared',
          value: trip.sharedWithGovernment ? 'Anonymous summary' : 'No, only on this phone',
        ),
      ]),
      const SectionHeader('Timeline'),
      for (var i = 0; i < segments.length; i++)
        _TimelineRow(segment: segments[i], trip: trip, last: i == segments.length - 1),
      const SectionHeader('Summary card'),
      MilestoneCardView(card: MilestoneGenerator.forTrip(trip, profile), route: trip.route),
      const SizedBox(height: Gaps.xl),
      TextButton.icon(
        style: TextButton.styleFrom(foregroundColor: AppColors.danger),
        onPressed: () => _delete(context, ref),
        icon: const Icon(Icons.delete_outline_rounded, size: 20),
        label: const Text('Delete this trip'),
      ),
    ]);
  }

  Future<void> _delete(BuildContext context, WidgetRef ref) async {
    final trips = ref.read(tripsProvider.notifier);
    final navigator = Navigator.of(context);
    final sure = await confirmSheet(
      context,
      title: 'Delete this trip?',
      message: 'It is removed from this phone and from your backup. This cannot be undone.',
      action: 'Delete trip',
      serious: true,
    );
    if (!sure) return;
    navigator.pop();
    await trips.delete(trip);
  }
}

class _TimelineRow extends StatelessWidget {
  const _TimelineRow({required this.segment, required this.trip, required this.last});
  final TripSegment segment;
  final Trip trip;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return IntrinsicHeight(
      child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SizedBox(
          width: 24,
          child: Column(children: [
            Container(
              width: 10,
              height: 10,
              margin: const EdgeInsets.only(top: 5, bottom: 3),
              decoration: BoxDecoration(
                color: segment.isStop ? AppColors.surface : AppColors.accent,
                shape: BoxShape.circle,
                border: Border.all(color: segment.isStop ? AppColors.faint : AppColors.accent, width: 2),
              ),
            ),
            if (!last) const Expanded(child: SizedBox(width: 2, child: ColoredBox(color: AppColors.line))),
          ]),
        ),
        const SizedBox(width: Gaps.s),
        Expanded(
          child: Padding(
            padding: EdgeInsets.only(bottom: last ? 0 : Gaps.l),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(
                segment.isStop
                    ? 'Stopped for ${Fmt.duration(segment.duration)}'
                    : '${trip.mode.label}, ${Fmt.km(segment.distanceMeters / 1000)}',
                style: text.titleSmall,
              ),
              Text(
                '${Fmt.time(segment.start)} – ${Fmt.time(segment.end)}',
                style: text.bodySmall?.copyWith(fontFeatures: AppTheme.figures),
              ),
            ]),
          ),
        ),
      ]),
    );
  }
}
