import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/data_source.dart';
import '../../providers/admin_providers.dart';
import '../portal_theme.dart';
import 'portal_widgets.dart';

/// The switch between live and sample data.
class DataSourceSwitch extends ConsumerWidget {
  const DataSourceSwitch({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final chosen = ref.watch(dataSourceProvider);
    return Semantics(
      container: true,
      label: 'Data source',
      child: PortalSegments(children: [
        for (final source in DataSource.values)
          PortalSegment(
            label: source.label,
            selected: source == chosen,
            tooltip: switch (source) {
              DataSource.live => 'Trips from the citizen app, as they arrive',
              DataSource.sample => 'Made-up trips, to explore the dashboard',
            },
            onTap: () => ref.read(dataSourceProvider.notifier).choose(source),
          ),
      ]),
    );
  }
}

/// Says that the data is made up or, for live data, what state the feed is in.
class DataSourceChip extends ConsumerWidget {
  const DataSourceChip({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(liveStatusProvider);
    return Semantics(
      liveRegion: true,
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        StatusDot(status == null ? PortalColors.orange : PortalColors.live(status)),
        const SizedBox(width: Gap.x1),
        Text(status?.label ?? 'Viewing Sample Data', style: Theme.of(context).textTheme.labelMedium),
      ]),
    );
  }
}
