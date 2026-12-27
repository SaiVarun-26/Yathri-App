import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/common_widgets.dart';
import '../../../core/widgets/panel.dart';
import '../../../core/widgets/sheet.dart';
import '../../../core/widgets/skeleton.dart';
import '../../analytics/providers/analytics_providers.dart';
import '../../trips/providers/trip_providers.dart';
import '../domain/goals.dart';
import '../domain/rewards.dart';
import '../providers/goals_providers.dart';
import '../providers/offers_providers.dart';
import 'badge_art.dart';

class RewardsScreen extends ConsumerWidget {
  const RewardsScreen({super.key});

  static const _meanings = {
    'XP': 'Points for every trip, more for longer and greener ones. Challenges and achievements add extra. '
        'XP takes you up the levels.',
    'Eco points': 'Earned when a trip pollutes less than the same trip by car. Walking and cycling earn the most.',
    'Green streak': 'Days in a row without a car, bike, auto or taxi.',
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final loading = ref.watch(tripsProvider.select((t) => t.isLoading && !t.hasValue));
    return SafeArea(
      child: ListView(
        key: const PageStorageKey('rewards'),
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(Gaps.page, Gaps.m, Gaps.page, Gaps.xxl),
        children: [
          const PageTitle('Rewards', trailing: MeaningsButton(_meanings)),
          const SizedBox(height: Gaps.m),
          if (loading)
            const TripListSkeleton()
          else ...const [_Level(), _Goals(), _Challenges(), _Achievements(), _Offers()],
        ],
      ),
    );
  }
}

class _Level extends ConsumerWidget {
  const _Level();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    final r = ref.watch(rewardsProvider);
    final next = r.xpForNextLevel;
    return Panel(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Level ${r.level}', style: text.bodySmall),
              Text(r.levelName, style: text.headlineMedium),
            ]),
          ),
          const SizedBox(width: Gaps.m),
          Text.rich(
            TextSpan(children: [
              TextSpan(text: Fmt.count(r.xp), style: text.titleLarge?.copyWith(fontFeatures: AppTheme.figures)),
              TextSpan(text: ' XP', style: text.bodySmall),
            ]),
          ),
        ]),
        const SizedBox(height: Gaps.l),
        ProgressBar(r.levelFraction, height: 8),
        const SizedBox(height: Gaps.s),
        Text(
          next == null ? 'You have reached the top level' : '${Fmt.count(next - r.xpIntoLevel)} XP to ${r.nextLevelName}',
          style: text.bodySmall,
        ),
        const Padding(padding: EdgeInsets.symmetric(vertical: Gaps.l), child: Divider()),
        FigureGrid(columns: 3, figures: [
          (Fmt.count(r.ecoPoints), 'Eco points'),
          ('${r.streakDays}', 'Green streak, days'),
          ('${r.longestStreakDays}', 'Best streak, days'),
        ]),
      ]),
    );
  }
}

class _Goals extends ConsumerWidget {
  const _Goals();

  Future<void> _edit(BuildContext context, WidgetRef ref, GoalProgress goal) async {
    final notifier = ref.read(goalsProvider.notifier);
    final current = ref.read(goalsValueProvider);
    final (title, label, initial) = switch (goal.kind) {
      GoalKind.walk => ('Walking goal', 'Kilometres a week', current.walkKmPerWeek),
      GoalKind.cycle => ('Cycling goal', 'Kilometres a week', current.cycleKmPerWeek),
      GoalKind.fuel => ('Fuel budget', '₹ a month, 0 for none', current.fuelBudgetPerMonth),
      GoalKind.eco => ('Green score goal', 'From 1 to 100', current.ecoScoreTarget.toDouble()),
    };
    final value = await showAppSheet<double>(
      context,
      title: title,
      builder: (_) => _NumberForm(label: label, initial: initial),
    );
    if (value == null || value < 0) return;
    await notifier.save(switch (goal.kind) {
      GoalKind.walk => current.copyWith(walkKmPerWeek: value < 1 ? 1 : value),
      GoalKind.cycle => current.copyWith(cycleKmPerWeek: value < 1 ? 1 : value),
      GoalKind.fuel => current.copyWith(fuelBudgetPerMonth: value),
      GoalKind.eco => current.copyWith(ecoScoreTarget: value.round().clamp(1, 100)),
    });
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final goals = ref.watch(goalProgressProvider);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const SectionHeader('Your goals'),
      PanelList(children: [
        for (final g in goals)
          _ProgressRow(
            title: g.title,
            detail: g.detail,
            fraction: g.isSet ? g.fraction : null,
            color: g.warning ? AppColors.danger : AppColors.accent,
            trailing: g.achieved && g.isSet
                ? const Icon(Icons.check_circle_rounded, color: AppColors.accent, size: 20)
                : const Icon(Icons.edit_outlined, size: 18, color: AppColors.faint),
            onTap: () => _edit(context, ref, g),
          ),
      ]),
    ]);
  }
}

class _NumberForm extends StatefulWidget {
  const _NumberForm({required this.label, required this.initial});
  final String label;
  final double initial;

  @override
  State<_NumberForm> createState() => _NumberFormState();
}

class _NumberFormState extends State<_NumberForm> {
  late final _value = TextEditingController(
    text: widget.initial == 0 ? '' : widget.initial.toStringAsFixed(widget.initial % 1 == 0 ? 0 : 1),
  );

  @override
  void dispose() {
    _value.dispose();
    super.dispose();
  }

  void _save() => Navigator.pop(context, double.tryParse(_value.text.trim()));

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        TextField(
          controller: _value,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          onSubmitted: (_) => _save(),
          decoration: InputDecoration(labelText: widget.label),
        ),
        const SizedBox(height: Gaps.l),
        FilledButton(onPressed: _save, child: const Text('Save')),
      ]);
}

class _Challenges extends ConsumerWidget {
  const _Challenges();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final challenges = ref.watch(rewardsProvider.select((r) => r.challenges));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const SectionHeader('This month\'s challenges'),
      PanelList(children: [
        for (final c in challenges)
          _ProgressRow(
            title: c.title,
            detail: '${c.description}\n'
                '${c.progress.toStringAsFixed(c.unit == 'days' ? 0 : 1)} of ${c.target.toStringAsFixed(0)} ${c.unit}',
            fraction: c.fraction,
            trailing: c.done
                ? const Tag('Done', color: AppColors.accent, background: AppColors.accentSoft)
                : Tag('+${c.rewardXp} XP'),
          ),
      ]),
    ]);
  }
}

class _ProgressRow extends StatelessWidget {
  const _ProgressRow({
    required this.title,
    required this.detail,
    required this.fraction,
    this.color = AppColors.accent,
    this.trailing,
    this.onTap,
  });
  final String title;
  final String detail;

  /// Null when there is nothing to measure yet.
  final double? fraction;
  final Color color;
  final Widget? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Semantics(
      button: onTap != null,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: Gaps.l, vertical: 14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(child: Text(title, style: text.titleSmall)),
              if (trailing != null) ...[const SizedBox(width: Gaps.m), trailing!],
            ]),
            const SizedBox(height: 2),
            Text(detail, style: text.bodySmall?.copyWith(fontFeatures: AppTheme.figures)),
            if (fraction case final fraction?) ...[
              const SizedBox(height: Gaps.m),
              ProgressBar(fraction, color: color),
            ],
          ]),
        ),
      ),
    );
  }
}

class _Achievements extends ConsumerWidget {
  const _Achievements();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final badges = ref.watch(rewardsProvider.select((r) => r.badges));
    final earned = badges.where((b) => b.earned).length;
    final text = Theme.of(context).textTheme;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SectionHeader('Achievements', trailing: Text('$earned of ${badges.length}', style: text.bodySmall)),
      Panel(
        padding: const EdgeInsets.symmetric(horizontal: Gaps.s, vertical: Gaps.m),
        child: LayoutBuilder(builder: (context, box) {
          final scale = MediaQuery.textScalerOf(context).scale(10) / 10;
          final across = (box.maxWidth / (104 * scale)).floor().clamp(2, 5);
          final width = box.maxWidth / across;
          return Wrap(children: [
            for (final b in badges) SizedBox(width: width, child: _Medal(badge: b)),
          ]);
        }),
      ),
    ]);
  }
}

/// A medal. Earned ones are gold; the ring around the others shows how far
/// along they are.
class _Medal extends StatelessWidget {
  const _Medal({required this.badge});
  final RewardBadge badge;

  Future<void> _open(BuildContext context) => showAppSheet<void>(
        context,
        title: badge.name,
        message: badge.description,
        builder: (context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          ProgressBar(badge.fraction, height: 8, color: badge.earned ? AppColors.gold : AppColors.accent),
          const SizedBox(height: Gaps.s),
          Text(
            badge.earned
                ? 'Earned'
                : '${badge.progress.toStringAsFixed(badge.progress % 1 == 0 ? 0 : 1)} of ${badge.target.toStringAsFixed(0)}',
            style: Theme.of(context).textTheme.bodyMedium,
          ),
        ]),
      );

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: '${badge.name}, ${badge.earned ? 'earned' : '${(badge.fraction * 100).round()}% of the way'}',
        excludeSemantics: true,
        child: InkWell(
          onTap: () => _open(context),
          borderRadius: BorderRadius.circular(Gaps.radiusSmall),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: Gaps.xs, vertical: Gaps.m),
            child: Column(children: [
              SizedBox.square(
                dimension: 60,
                child: Stack(fit: StackFit.expand, alignment: Alignment.center, children: [
                  if (!badge.earned)
                    CircularProgressIndicator(
                      value: badge.fraction,
                      strokeWidth: 3,
                      strokeCap: StrokeCap.round,
                      backgroundColor: AppColors.well,
                      color: AppColors.accent,
                    ),
                  Padding(
                    padding: EdgeInsets.all(badge.earned ? 0 : 7),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: badge.earned ? AppColors.goldSoft : AppColors.well,
                        border: badge.earned ? Border.all(color: AppColors.gold, width: 2) : null,
                      ),
                      child: Icon(
                        badgeIcon(badge.id),
                        size: badge.earned ? 28 : 22,
                        color: badge.earned ? AppColors.goldText : AppColors.faint,
                      ),
                    ),
                  ),
                ]),
              ),
              const SizedBox(height: Gaps.s),
              Text(
                badge.name,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context)
                    .textTheme
                    .labelSmall
                    ?.copyWith(color: badge.earned ? AppColors.ink : AppColors.muted),
              ),
            ]),
          ),
        ),
      );
}

class _Offers extends ConsumerWidget {
  const _Offers();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final offers = ref.watch(partnerOffersProvider).value ?? const <PartnerOffer>[];
    final rewards = ref.watch(rewardsProvider);
    final text = Theme.of(context).textTheme;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const SectionHeader('Partner offers'),
      if (offers.isEmpty)
        Text(
          'No offers yet. When a partner announces one it appears here, and your level decides which you can use.',
          style: text.bodyMedium?.copyWith(color: AppColors.muted),
        )
      else
        PanelList(inset: PanelRow.iconInset, children: [
          for (final o in offers)
            PanelRow(
              icon: RewardsEngine.isUnlocked(o, rewards) ? Icons.local_offer_outlined : Icons.lock_outline_rounded,
              title: o.title,
              subtitle: o.partner,
              trailing: RewardsEngine.isUnlocked(o, rewards)
                  ? const Tag('Unlocked', color: AppColors.accent, background: AppColors.accentSoft)
                  : Tag('Level ${o.requiredLevel}'),
            ),
        ]),
    ]);
  }
}
