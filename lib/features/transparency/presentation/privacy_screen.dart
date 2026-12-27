import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/common_widgets.dart';
import '../../../core/widgets/soft_card.dart';
import '../../auth/providers/auth_providers.dart';
import '../../fuel/providers/fuel_providers.dart';
import '../../government/regions/regions.dart';
import '../../places/providers/places_providers.dart';
import '../../rewards/providers/goals_providers.dart';
import '../../settings/data/settings_repository.dart';
import '../../settings/providers/settings_providers.dart';
import '../../trips/presentation/widgets/status_card.dart';
import '../../trips/providers/tracking_providers.dart';
import '../../trips/providers/trip_providers.dart';
import '../domain/transparency_log.dart';
import '../providers/transparency_providers.dart';

class PrivacyScreen extends ConsumerWidget {
  const PrivacyScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final settings = ref.watch(settingsProvider).value ?? const AppSettings();
    final tracking = ref.watch(trackingProvider);
    final logs = ref.watch(transparencyProvider).value ?? const <TransparencyLog>[];
    final cloud = ref.watch(firebaseAvailableProvider);
    final uploads = logs.where((l) => l.kind == TransparencyKind.sharedAnonymous).toList();

    return SafeArea(
      child: ListView(
        key: const PageStorageKey('privacy'),
        physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Text('Privacy', style: theme.textTheme.displaySmall),
          ),
          const SizedBox(height: 16),
          const _ScoreCard(),
          const SectionHeader('Controls'),
          SoftCard(
            padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 6),
            child: Column(children: [
              SwitchListTile(
                value: tracking.serviceRunning,
                title: const Text('Automatic trip detection'),
                subtitle: const Text('Runs in the background, even when the screen is off.'),
                onChanged: (v) async {
                  HapticFeedback.selectionClick();
                  final n = ref.read(trackingProvider.notifier);
                  if (!v) return n.disable();
                  final messenger = ScaffoldMessenger.of(context);
                  final service = ref.read(trackingServiceProvider);
                  final fix = TrackingProblem.of(await n.enable(), service);
                  if (fix == null) return;
                  messenger.showSnackBar(SnackBar(
                    content: Text(fix.message),
                    action: fix.open == null ? null : SnackBarAction(label: fix.button, onPressed: () => fix.open!()),
                  ));
                },
              ),
              const Divider(height: 1),
              SwitchListTile(
                value: settings.shareAnonymously,
                title: const Text('Share anonymous travel summaries'),
                subtitle: const Text('Helps plan roads and transport. You can turn this off any time.'),
                onChanged: (v) {
                  HapticFeedback.selectionClick();
                  ref.read(settingsProvider.notifier).setSharing(v);
                },
              ),
            ]),
          ),
          if (!cloud)
            const Padding(
              padding: EdgeInsets.only(top: 12),
              child: SoftCard(
                color: AppColors.goldSoft,
                child: Text('Cloud is not configured. All your data stays on this phone and nothing is shared.'),
              ),
            ),
          const SectionHeader('Stored on your phone'),
          const _StoredCard(),
          const SectionHeader('What the Government can see'),
          const _Ledger(),
          const SectionHeader('Government uploads'),
          _UploadHistory(uploads: uploads, sharing: settings.shareAnonymously),
          const SectionHeader('Your data'),
          const _DataActions(),
        ],
      ),
    );
  }
}

class _ScoreCard extends ConsumerWidget {
  const _ScoreCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final score = ref.watch(privacyScoreProvider);
    final factors = ref.watch(privacyFactorsProvider);
    return SoftCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          SizedBox(
            width: 72,
            height: 72,
            child: Stack(alignment: Alignment.center, children: [
              TweenAnimationBuilder<double>(
                tween: Tween(end: score / 100),
                duration: const Duration(milliseconds: 700),
                curve: Curves.easeOutCubic,
                builder: (_, v, _) => SizedBox.expand(
                  child: CircularProgressIndicator(
                    value: v,
                    strokeWidth: 7,
                    backgroundColor: AppColors.line,
                    color: AppColors.forest,
                    strokeCap: StrokeCap.round,
                  ),
                ),
              ),
              Text('$score', style: theme.textTheme.titleLarge),
            ]),
          ),
          const SizedBox(width: 18),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Privacy score', style: theme.textTheme.titleLarge),
              const SizedBox(height: 2),
              Text('How little of your data ever leaves this phone.', style: theme.textTheme.bodySmall),
            ]),
          ),
        ]),
        const SizedBox(height: 16),
        for (final f in factors)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(
                f.points == f.maxPoints ? Icons.check_circle_rounded : Icons.info_outline_rounded,
                size: 20,
                color: f.points == f.maxPoints ? AppColors.forest : AppColors.gold,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(f.label, style: theme.textTheme.titleMedium),
                  Text(f.explanation, style: theme.textTheme.bodySmall),
                ]),
              ),
              Text('${f.points}/${f.maxPoints}', style: theme.textTheme.bodySmall),
            ]),
          ),
      ]),
    );
  }
}

class _StoredCard extends ConsumerWidget {
  const _StoredCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final s = ref.watch(storedDataSummaryProvider);
    final backedUp = ref.watch(authSessionProvider).value?.cloud ?? false;
    return SoftCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: StatTile(value: Fmt.count(s.trips), label: 'Trips')),
          Expanded(child: StatTile(value: Fmt.count(s.routePoints), label: 'Route points')),
          Expanded(
            child: StatTile(value: s.since == null ? '–' : DateFormat('MMM y').format(s.since!), label: 'Since'),
          ),
        ]),
        const SizedBox(height: 14),
        Text(
          'Exact routes, your own names for places and your vehicle details are kept on this phone only. '
          'They are left out of Google\'s phone backup too.',
          style: theme.textTheme.bodySmall,
        ),
        const SizedBox(height: 8),
        Text(
          backedUp
              ? 'Your private FlowAtlas account keeps a copy of each trip without its route: start and end area, start '
                  'and end time, mode and how sure the app was of it, distance, time spent moving, top speed, cost, and '
                  'whether you corrected or shared the trip. It is stored under a random account number. Other people '
                  'and the Government dashboard cannot open it; only the administrators of FlowAtlas\'s own database '
                  'could. It cannot be moved to a new phone, or recovered after the app is removed.'
              : 'Cloud backup is off, so everything else about your trips is on this phone only as well.',
          style: theme.textTheme.bodySmall,
        ),
        const SizedBox(height: 8),
        Text(
          'To draw maps and name areas, the app asks OpenStreetMap and your phone\'s map service about that '
          'neighbourhood. Your trips and identity are not sent.',
          style: theme.textTheme.bodySmall,
        ),
      ]),
    );
  }
}

class _Ledger extends StatelessWidget {
  const _Ledger();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    Widget row(IconData icon, Color c, String text) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: Row(children: [
            Icon(icon, size: 20, color: c),
            const SizedBox(width: 12),
            Expanded(child: Text(text, style: theme.textTheme.bodyMedium)),
          ]),
        );

    return SoftCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Never shared', style: theme.textTheme.titleMedium?.copyWith(color: AppColors.danger)),
        const SizedBox(height: 6),
        for (final t in const [
          'Your name, phone number or email',
          'Exact GPS locations',
          'Your routes',
          'Any ID that could link trips to you',
        ])
          row(Icons.block_rounded, AppColors.danger, t),
        const Divider(height: 28),
        Text('Shared only if you allow it', style: theme.textTheme.titleMedium?.copyWith(color: AppColors.forest)),
        const SizedBox(height: 6),
        for (final t in const [
          'Start and end area (about 1 km wide)',
          'Mode of transport',
          'Distance, rounded to 0.5 km',
          'Duration, rounded to 5 minutes',
          'Date and hour of travel, never the exact time',
        ])
          row(Icons.check_circle_rounded, AppColors.forest, t),
        const SizedBox(height: 10),
        Text(
          'Why: many anonymous summaries together help plan buses, roads and parking. Each one goes only to the '
          'government of the region the trip started in, or ended in if it started elsewhere: ${Regions.names}. '
          'Trips outside these are not sent. No time of arrival is stored, but a dashboard that is open when a '
          'summary arrives shows when it did, for the latest one only.',
          style: theme.textTheme.bodySmall,
        ),
      ]),
    );
  }
}

/// Every summary the Government has been sent, newest first.
class _UploadHistory extends StatefulWidget {
  const _UploadHistory({required this.uploads, required this.sharing});
  final List<TransparencyLog> uploads;
  final bool sharing;

  @override
  State<_UploadHistory> createState() => _UploadHistoryState();
}

class _UploadHistoryState extends State<_UploadHistory> {
  static const _step = 10;
  int _shown = _step;

  @override
  Widget build(BuildContext context) {
    final uploads = widget.uploads;
    final theme = Theme.of(context);
    if (uploads.isEmpty) {
      return SoftCard(
        child: Text(
          widget.sharing
              ? 'Sharing is on. Your next finished trip in ${Regions.names} will be shared and listed here.'
              : 'Nothing has been shared. Sharing is off.',
          style: theme.textTheme.bodyMedium,
        ),
      );
    }
    final fmt = DateFormat('d MMM, h:mm a');
    return SoftCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: StatTile(value: Fmt.count(uploads.length), label: 'Summaries shared')),
          Expanded(
            child: StatTile(
              value: DateFormat('d MMM').format(uploads.first.time),
              label: 'Last upload, ${DateFormat('h:mm a').format(uploads.first.time)}',
            ),
          ),
        ]),
        const Divider(height: 28),
        for (final u in uploads.take(_shown))
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Icon(Icons.upload_rounded, size: 18, color: AppColors.terracotta),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(fmt.format(u.time), style: theme.textTheme.titleMedium),
                  Text(u.detail, style: theme.textTheme.bodySmall),
                ]),
              ),
            ]),
          ),
        if (uploads.length > _shown)
          TextButton(
            onPressed: () => setState(() => _shown += _step * 3),
            child: Text('Show older (${Fmt.count(uploads.length - _shown)} more)'),
          ),
      ]),
    );
  }
}

class _DataActions extends ConsumerStatefulWidget {
  const _DataActions();

  @override
  ConsumerState<_DataActions> createState() => _DataActionsState();
}

class _DataActionsState extends ConsumerState<_DataActions> {
  bool _busy = false;

  Future<void> _download() async {
    final messenger = ScaffoldMessenger.of(context);
    final service = ref.read(privacyDataServiceProvider);
    setState(() => _busy = true);
    try {
      final file = await service.exportAll();
      await SharePlus.instance.share(ShareParams(files: [XFile(file.path)], text: 'My FlowAtlas data'));
    } catch (_) {
      messenger.showSnackBar(const SnackBar(content: Text('Could not export your data. Please try again.')));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _delete() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete all my data?'),
        content: const Text(
          'This erases your trips, place names, vehicle details, goals and activity log from this phone '
          'and from your private backup. It cannot be undone.\n\n'
          'Anonymous summaries already shared carry no ID, so they cannot be traced back to you or removed. '
          'Sharing will be switched off.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(foregroundColor: AppColors.danger),
            child: const Text('Delete everything'),
          ),
        ],
      ),
    );
    if (confirm != true || !mounted) return;

    // Resolve everything before awaiting; the screen may rebuild meanwhile.
    final messenger = ScaffoldMessenger.of(context);
    final service = ref.read(privacyDataServiceProvider);
    final settings = ref.read(settingsProvider.notifier);
    ref.read(tripsProvider.notifier).forget([for (final t in ref.read(tripListProvider)) t.id]);
    setState(() => _busy = true);
    try {
      await service.deleteAll();
      await settings.setSharing(false);
      ref
        ..invalidate(tripsProvider)
        ..invalidate(transparencyProvider)
        ..invalidate(placesProvider)
        ..invalidate(fuelProfileProvider)
        ..invalidate(goalsProvider);
      messenger.showSnackBar(const SnackBar(content: Text('Your data has been deleted.')));
    } catch (_) {
      messenger.showSnackBar(const SnackBar(content: Text('Could not delete everything. Please try again.')));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return SoftCard(
      child: Column(children: [
        SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            onPressed: _busy ? null : _download,
            icon: const Icon(Icons.download_rounded),
            label: const Text('Download my data'),
          ),
        ),
        const SizedBox(height: 12),
        SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            style: OutlinedButton.styleFrom(foregroundColor: AppColors.danger),
            onPressed: _busy ? null : _delete,
            icon: const Icon(Icons.delete_outline_rounded),
            label: const Text('Delete my data'),
          ),
        ),
      ]),
    );
  }
}
