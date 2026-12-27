import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/admin_providers.dart';
import 'widgets/filter_bar.dart';
import 'widgets/region_map.dart';
import 'widgets/time_slider.dart';
import 'widgets/traffic_panel.dart';

/// The whole region by its largest areas first, then one level down at a time,
/// to the density of trips in the smallest. The levels come from the region's
/// config.
class TrafficMapPage extends ConsumerWidget {
  const TrafficMapPage({super.key, required this.filters});

  /// Whether the filters lie over the map. On small screens they have a row
  /// of their own above it.
  final bool filters;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final open = ref.watch(selectedAreaProvider);
    final region = ref.watch(regionProvider);
    final content = MapContent(
      open: open,
      level: region.levelInside(open),
      areas: region.childrenOf(open).isEmpty ? const [] : ref.watch(areaTrafficProvider(open)),
      cells: ref.watch(heatProvider),
      mostTrips: ref.watch(mapScaleProvider),
      cellKm: ref.watch(heatBlockProvider),
      mostInCell: ref.watch(heatScaleProvider),
      loading: ref.watch(adminTripsProvider).isLoading,
    );
    return MapWithPanel(
      map: (beside) => RegionMap(
        content: content,
        onOpen: ref.read(selectedAreaProvider.notifier).select,
        toolbar: filters ? const TrafficFilterBar(floating: true) : null,
        footer: const TimeSlider(),
        besidePanel: beside,
      ),
      panel: const TrafficPanel(),
    );
  }
}
