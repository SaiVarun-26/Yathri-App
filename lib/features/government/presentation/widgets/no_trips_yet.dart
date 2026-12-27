import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../providers/admin_providers.dart';
import '../portal_theme.dart';

/// Stands in for every page of figures until the first real trip arrives.
class NoTripsYet extends ConsumerWidget {
  const NoTripsYet({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final checking = ref.watch(recentSnapshotProvider.select((s) => s.isLoading));
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const _FromPhoneToHere(),
            const SizedBox(height: 24),
            Text(
              'No trips have been received yet.',
              style: theme.textTheme.titleLarge,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              'Install the Yathri Citizen App and complete a journey to begin receiving anonymous mobility data.',
              style: theme.textTheme.bodyLarge,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              'The first trip in ${ref.watch(regionProvider).name} appears here by itself. '
              'Sharing must be on in the app.',
              style: theme.textTheme.bodySmall,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 20),
            OutlinedButton.icon(
              onPressed: checking ? null : () => reloadTrips(ref),
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: Text(checking ? 'Checking…' : 'Refresh'),
            ),
          ]),
        ),
      ),
    );
  }
}

/// A phone, the database and this dashboard, joined by dotted lines.
class _FromPhoneToHere extends StatelessWidget {
  const _FromPhoneToHere();

  @override
  Widget build(BuildContext context) => const ExcludeSemantics(
        child: FittedBox(
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            _Stop(Icons.smartphone_rounded, strong: true),
            _Dots(),
            _Stop(Icons.cloud_outlined),
            _Dots(),
            _Stop(Icons.insert_chart_outlined_rounded),
          ]),
        ),
      );
}

class _Stop extends StatelessWidget {
  const _Stop(this.icon, {this.strong = false});
  final IconData icon;
  final bool strong;

  @override
  Widget build(BuildContext context) => Container(
        width: strong ? 72 : 56,
        height: strong ? 72 : 56,
        decoration: BoxDecoration(
          color: strong ? PortalColors.accent : PortalColors.surface,
          border: Border.all(color: strong ? PortalColors.accent : PortalColors.line),
          shape: BoxShape.circle,
        ),
        child: Icon(icon, size: strong ? 34 : 26, color: strong ? Colors.white : PortalColors.inkMuted),
      );
}

class _Dots extends StatelessWidget {
  const _Dots();

  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        for (var i = 0; i < 5; i++)
          Container(
            width: 4,
            height: 4,
            margin: const EdgeInsets.symmetric(horizontal: 4),
            decoration: const BoxDecoration(color: PortalColors.bar, shape: BoxShape.circle),
          ),
      ]);
}
