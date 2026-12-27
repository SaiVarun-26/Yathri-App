import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/data_source.dart';
import '../../providers/admin_providers.dart';
import '../portal_theme.dart';
import 'portal_widgets.dart';

/// The switch between live and sample data.
class DataSourceSwitch extends ConsumerWidget {
  const DataSourceSwitch({super.key, this.onSignIn});

  /// Opens the sign-in page. Set when nobody is signed in, as live data then
  /// needs an account first.
  final VoidCallback? onSignIn;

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
              DataSource.live when onSignIn != null => 'Sign in to see live data',
              DataSource.live => 'Trips from the citizen app, as they arrive',
              DataSource.sample => 'Made-up trips, to explore the dashboard',
            },
            onTap: () => source == DataSource.live && onSignIn != null
                ? onSignIn!()
                : ref.read(dataSourceProvider.notifier).choose(source),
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
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: status == null ? const Color(0xFFF6E2D6) : PortalColors.surface,
          border: Border.all(color: status == null ? const Color(0xFFF6E2D6) : PortalColors.line),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (status != null) ...[StatusDot(PortalColors.live(status)), const SizedBox(width: 6)],
          Text(
            status?.label ?? 'Viewing Sample Data',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: status == null ? const Color(0xFF8E3A1B) : PortalColors.ink,
                  fontWeight: FontWeight.w600,
                ),
          ),
        ]),
      ),
    );
  }
}
