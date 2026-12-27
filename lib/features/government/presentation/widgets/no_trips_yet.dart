import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../providers/admin_providers.dart';
import '../portal_theme.dart';
import 'portal_widgets.dart';

/// Stands in for every page of figures until the first real trip arrives.
class NoTripsYet extends ConsumerWidget {
  const NoTripsYet({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final checking = ref.watch(recentSnapshotProvider.select((s) => s.isLoading));
    return PortalNotice(
      title: 'No trips have been received yet.',
      message: 'Install the FlowAtlas Citizen App and complete a journey to begin receiving anonymous mobility data.',
      action: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(
          'The first trip in ${ref.watch(regionProvider).name} appears by itself once sharing is on in the app.',
          style: theme.textTheme.bodySmall,
        ),
        const SizedBox(height: Gap.x2),
        OutlinedButton.icon(
          onPressed: checking ? null : () => reloadTrips(ref),
          icon: const Icon(Icons.refresh_rounded),
          label: Text(checking ? 'Checking…' : 'Refresh'),
        ),
      ]),
    );
  }
}
