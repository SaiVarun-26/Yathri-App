import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/panel.dart';
import '../../../fuel/domain/fuel_profile.dart';
import '../../../fuel/providers/fuel_providers.dart';
import '../../../places/domain/place_book.dart';
import '../../../places/providers/places_providers.dart';
import '../../domain/trip.dart';
import '../mode_visuals.dart';
import '../trip_detail_screen.dart';
import 'route_preview.dart';

/// "Home → Work", or "Around Home" for a trip that ends where it began.
String tripTitle(Trip trip, PlaceNamer namer) {
  final to = namer.name(trip.destinationZone);
  return trip.originZone == trip.destinationZone ? 'Around $to' : '${namer.name(trip.originZone)} → $to';
}

/// One trip: the shape of its route, where it went, how far, how long and what
/// it cost.
class TripRow extends ConsumerWidget {
  const TripRow({super.key, required this.trip});
  final Trip trip;

  /// Where the line under a row begins.
  static const inset = Gaps.l + 48 + Gaps.m;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    final title = tripTitle(trip, ref.watch(placeNamerProvider));
    final cost = FuelCalculator.tripCost(trip, ref.watch(fuelProfileValueProvider));
    final costText = cost < 1 ? 'Free' : Fmt.rupees(cost);
    final facts = '${Fmt.km(trip.distanceKm)} · ${Fmt.duration(trip.duration)}';

    return Semantics(
      button: true,
      label: '$title. ${trip.modeText}, $facts, ${Fmt.time(trip.startTime)}, $costText',
      excludeSemantics: true,
      child: InkWell(
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => TripDetailScreen(tripId: trip.id)),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: Gaps.l, vertical: Gaps.m),
          child: Row(children: [
            RoutePreview(route: trip.route, fallback: trip.mode.icon),
            const SizedBox(width: Gaps.m),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: text.titleSmall, maxLines: 1, overflow: TextOverflow.ellipsis),
                const SizedBox(height: 3),
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Icon(trip.mode.icon, size: 16, color: AppColors.muted),
                  const SizedBox(width: 5),
                  Expanded(
                    child: Text(
                      trip.modeIsUncertain ? '${trip.modeText} · $facts' : facts,
                      style: text.bodySmall?.copyWith(fontFeatures: AppTheme.figures),
                      maxLines: trip.modeIsUncertain ? 2 : 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ]),
              ]),
            ),
            const SizedBox(width: Gaps.m),
            Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Text(Fmt.time(trip.startTime), style: text.bodySmall?.copyWith(fontFeatures: AppTheme.figures)),
              const SizedBox(height: 3),
              Text(costText, style: text.labelMedium?.copyWith(fontFeatures: AppTheme.figures)),
            ]),
          ]),
        ),
      ),
    );
  }
}

/// A few trips in one panel. For long histories the diary builds one of these
/// per day, as each scrolls into view.
class TripList extends StatelessWidget {
  const TripList({super.key, required this.trips});
  final List<Trip> trips;

  @override
  Widget build(BuildContext context) =>
      PanelList(inset: TripRow.inset, children: [for (final t in trips) TripRow(key: ValueKey(t.id), trip: t)]);
}
