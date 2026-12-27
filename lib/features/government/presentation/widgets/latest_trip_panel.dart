import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../trips/presentation/mode_visuals.dart';
import '../../domain/incoming_trip.dart';
import '../../providers/admin_providers.dart';
import '../portal_theme.dart';
import 'portal_widgets.dart';

/// The last summary to arrive, so an officer can check that phones are getting
/// through. Shows what the database holds and when this page received it,
/// never a zone's coordinates or anything about the traveller.
class LatestTripPanel extends ConsumerWidget {
  const LatestTripPanel({super.key, required this.latest});
  final IncomingTrip latest;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final region = ref.watch(regionProvider);
    final IncomingTrip(:id, :trip, :receivedAt) = latest;
    final details = {
      'Time received': receivedAt == null
          ? 'Before this page connected'
          : DateFormat('d MMM, h:mm a').format(region.config.clock.fromEpoch(receivedAt.millisecondsSinceEpoch)),
      'Origin zone': region.nameOf(trip.originZone),
      'Destination zone': region.nameOf(trip.destinationZone),
      'Transport mode': trip.mode.label,
      'Distance': region.config.distance(trip.distanceKm, exact: true),
      'Duration': trip.durationMinutes == 0 ? 'Under 5 min' : '${trip.durationMinutes} min',
      'Region': region.name,
      'Upload status': 'Received and counted',
      'Data source': 'Citizen App',
      'Trip ID': id,
    };
    return PortalPanel(
      child: PortalFigures(minWidth: 150, children: [
        for (final MapEntry(key: label, :value) in details.entries)
          _Detail(label: label, value: value, icon: label == 'Transport mode' ? trip.mode.icon : null),
      ]),
    );
  }
}

class _Detail extends StatelessWidget {
  const _Detail({required this.label, required this.value, this.icon});
  final String label;
  final String value;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return MergeSemantics(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        Text(label, style: theme.textTheme.bodySmall),
        const SizedBox(height: 2),
        Row(children: [
          if (icon != null) ...[Icon(icon, size: 16, color: PortalColors.inkMuted), const SizedBox(width: 6)],
          Expanded(child: Text(value, style: theme.textTheme.labelLarge)),
        ]),
      ]),
    );
  }
}
