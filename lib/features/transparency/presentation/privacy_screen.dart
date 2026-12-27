import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/common_widgets.dart';
import '../../../core/widgets/panel.dart';
import '../../auth/domain/user_profile.dart';
import '../../auth/providers/auth_providers.dart';
import '../../government/regions/regions.dart';
import '../../settings/presentation/settings_screen.dart';
import '../../settings/providers/settings_providers.dart';
import '../domain/transparency_log.dart';
import '../providers/transparency_providers.dart';
import 'data_actions.dart';

/// What is kept, where, and exactly what has been shared.
class PrivacyScreen extends ConsumerWidget {
  const PrivacyScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => SafeArea(
        child: ListView(
          key: const PageStorageKey('privacy'),
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(Gaps.page, Gaps.m, Gaps.page, Gaps.xxl),
          children: [
            const PageTitle('Privacy'),
            const SizedBox(height: Gaps.m),
            const _Score(),
            const SectionHeader('Your choices'),
            const PanelList(children: [SharingSwitch(), DetectionSwitch()]),
            if (!ref.watch(firebaseAvailableProvider))
              const Padding(
                padding: EdgeInsets.only(top: Gaps.m),
                child: Text('The cloud is not set up. Everything stays on this phone and nothing is shared.'),
              ),
            const SectionHeader('What the Government can see'),
            const _Ledger(),
            const SectionHeader('What has been shared'),
            const _UploadHistory(),
            const SectionHeader('On this phone'),
            const _OnPhone(),
            const SectionHeader('In your account'),
            const _InAccount(),
            const SectionHeader('Your data'),
            const DataActions(),
          ],
        ),
      );
}

class _Score extends ConsumerWidget {
  const _Score();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    final score = ref.watch(privacyScoreProvider);
    return PanelList(children: [
      Padding(
        padding: const EdgeInsets.all(Gaps.l),
        child: Row(children: [
          SizedBox.square(
            dimension: 64,
            child: Stack(fit: StackFit.expand, children: [
              TweenAnimationBuilder<double>(
                tween: Tween(end: score / 100),
                duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : Motion.slow,
                curve: Motion.curve,
                builder: (_, v, _) => CircularProgressIndicator(
                  value: v,
                  strokeWidth: 6,
                  strokeCap: StrokeCap.round,
                  backgroundColor: AppColors.well,
                ),
              ),
              Center(child: Text('$score', textScaler: TextScaler.noScaling, style: text.headlineSmall)),
            ]),
          ),
          const SizedBox(width: Gaps.l),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Privacy score', style: text.titleLarge),
              Text('Out of 100. The less leaves this phone, the higher it is.', style: text.bodySmall),
            ]),
          ),
        ]),
      ),
      for (final f in ref.watch(privacyFactorsProvider))
        PanelRow(
          title: f.label,
          subtitle: f.explanation,
          trailing: Text(
            '${f.points}/${f.maxPoints}',
            style: text.bodySmall?.copyWith(fontFeatures: AppTheme.figures),
          ),
        ),
    ]);
  }
}

class _Ledger extends StatelessWidget {
  const _Ledger();

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    Widget line(IconData icon, Color color, String fact) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(icon, size: 20, color: color),
            const SizedBox(width: Gaps.m),
            Expanded(child: Text(fact, style: text.bodyMedium)),
          ]),
        );

    return Panel(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Never', style: text.titleMedium),
        const SizedBox(height: Gaps.s),
        for (final fact in const [
          'Your name, phone number or email',
          'Exact GPS locations',
          'Your routes',
          'Any ID that could link trips to you',
        ])
          line(Icons.close_rounded, AppColors.danger, fact),
        const Padding(padding: EdgeInsets.symmetric(vertical: Gaps.m), child: Divider()),
        Text('Only if you allow it', style: text.titleMedium),
        const SizedBox(height: Gaps.s),
        for (final fact in const [
          'Start and end area (about 1 km wide)',
          'Mode of transport',
          'Distance, rounded to 0.5 km',
          'Duration, rounded to 5 minutes',
          'Date and hour of travel, never the exact time',
        ])
          line(Icons.check_rounded, AppColors.accent, fact),
        const SizedBox(height: Gaps.m),
        Text(
          'Many anonymous summaries together help plan buses, roads and parking. Each one goes only to the government of '
          'the region the trip started in, or ended in if it started elsewhere: ${Regions.names}. Trips outside these '
          'are not sent. Summaries travel over a connection of their own, apart from your account. No time of arrival is '
          'stored, but a dashboard that is open when a summary arrives shows when it did, for the latest one only.',
          style: text.bodySmall,
        ),
      ]),
    );
  }
}

/// Every summary the Government has been sent, newest first.
class _UploadHistory extends ConsumerStatefulWidget {
  const _UploadHistory();

  @override
  ConsumerState<_UploadHistory> createState() => _UploadHistoryState();
}

class _UploadHistoryState extends ConsumerState<_UploadHistory> {
  static const _first = 5;
  int _shown = _first;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final sharing = ref.watch(settingsProvider.select((s) => s.value?.shareAnonymously ?? false));
    final uploads = [
      for (final log in ref.watch(transparencyProvider).value ?? const <TransparencyLog>[])
        if (log.kind == TransparencyKind.sharedAnonymous) log,
    ];
    if (uploads.isEmpty) {
      return Panel(
        child: Text(
          sharing
              ? 'Sharing is on. Your next finished trip in ${Regions.names} will be shared and listed here.'
              : 'Nothing has been shared. Sharing is off.',
          style: text.bodyMedium,
        ),
      );
    }
    final when = DateFormat('d MMM, h:mm a');
    return PanelList(children: [
      Padding(
        padding: const EdgeInsets.all(Gaps.l),
        child: FigureGrid(figures: [
          (Fmt.count(uploads.length), 'Summaries shared'),
          (DateFormat('d MMM').format(uploads.first.time), 'Last one, ${DateFormat('h:mm a').format(uploads.first.time)}'),
        ]),
      ),
      for (final u in uploads.take(_shown)) PanelRow(title: when.format(u.time), subtitle: u.detail),
      if (uploads.length > _shown)
        PanelRow(
          title: 'Show older',
          value: '${Fmt.count(uploads.length - _shown)} more',
          chevron: false,
          onTap: () => setState(() => _shown += 30),
        ),
    ]);
  }
}

class _OnPhone extends ConsumerWidget {
  const _OnPhone();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    final s = ref.watch(storedDataSummaryProvider);
    final since = s.since;
    return Panel(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        FigureGrid(columns: 3, figures: [
          (Fmt.count(s.trips), 'Trips'),
          (Fmt.count(s.routePoints), 'Route points'),
          (since == null ? '–' : DateFormat('MMM y').format(since), 'Since'),
        ]),
        const SizedBox(height: Gaps.l),
        Text(
          'Exact routes, your own names for places and your vehicle details are kept on this phone only. They are left '
          'out of Google\'s phone backup too.\n\n'
          'To draw maps and name areas, the app asks OpenStreetMap and your phone\'s map service about that '
          'neighbourhood. Your trips and identity are not sent.',
          style: text.bodySmall,
        ),
      ]),
    );
  }
}

/// Every detail the cloud holds, with its real value.
class _InAccount extends ConsumerWidget {
  const _InAccount();

  static const _tripCopy = 'a copy of each trip without its route: start and end area, start and end time, mode and how '
      'sure the app was of it, distance, time spent moving, top speed, cost, and whether you corrected or shared the '
      'trip.';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    final account = ref.watch(currentAccountProvider);
    final cloud = ref.watch(authSessionProvider.select((s) => s.value?.cloud ?? false));

    if (!cloud || account == null) {
      return Panel(child: Text('Nothing. Your trips are on this phone only.', style: text.bodyMedium));
    }
    if (account.isGuest) {
      return Panel(
        child: Text(
          'You have no account. A private backup under a random number keeps $_tripCopy It cannot be moved to a new '
          'phone or recovered after the app is removed, unless you sign in first.\n\n'
          'Other people and the Government dashboard cannot open it; only the administrators of FlowAtlas\'s own '
          'database could.',
          style: text.bodyMedium,
        ),
      );
    }

    final profile = ref.watch(userProfileProvider);
    final day = DateFormat('d MMM y, h:mm a');
    return PanelList(children: [
      PanelRow(title: 'Name', value: account.name.isEmpty ? 'None' : account.name),
      PanelRow(title: 'Email', value: account.email),
      PanelRow(title: 'Photo', value: account.photoUrl == null ? 'None' : 'A link to your Google photo'),
      ...switch (profile) {
        AsyncValue(value: final p?) => [
            PanelRow(title: 'Country', value: Countries.nameOf(p.country)),
            PanelRow(title: 'Sharing choice', value: p.consent ? 'On' : 'Off'),
            PanelRow(title: 'First sign-in', value: day.format(p.createdAt)),
            PanelRow(title: 'Last sign-in', value: day.format(p.lastLogin)),
          ],
        AsyncValue(isLoading: true) => const [PanelRow(title: 'Reading the rest…')],
        _ => const [PanelRow(title: 'The rest could not be read right now')],
      },
      Padding(
        padding: const EdgeInsets.all(Gaps.l),
        child: Text(
          'And $_tripCopy\n\n'
          'Only you can open this. The Government dashboard cannot, and nor can other people. The administrators of '
          'FlowAtlas\'s own database could.',
          style: text.bodySmall,
        ),
      ),
    ]);
  }
}
