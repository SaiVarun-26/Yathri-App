import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/common_widgets.dart';
import '../../../../core/widgets/panel.dart';
import '../../providers/tracking_providers.dart';
import '../../services/trip_detection_engine.dart';
import '../live_trip_screen.dart';
import '../tracking_problem.dart';
import 'live_trip.dart';

enum _Now { off, paused, waiting, detecting, travelling }

/// What FlowAtlas is doing right now. One quiet line while there is nothing to
/// say, a map while a trip is being recorded.
class StatusPanel extends ConsumerWidget {
  const StatusPanel({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Not the position: only the live map follows that.
    final now = ref.watch(trackingProvider.select((t) => !t.serviceRunning
        ? _Now.off
        : !t.gpsEnabled
            ? _Now.paused
            : switch (t.phase) {
                TrackingPhase.waiting => _Now.waiting,
                TrackingPhase.detecting => _Now.detecting,
                TrackingPhase.travelling => _Now.travelling,
              }));
    ref.listen(trackingProvider.select((t) => t.phase == TrackingPhase.travelling), (was, travelling) {
      if (travelling && was == false) HapticFeedback.mediumImpact();
    });

    return AnimatedSize(
      duration: Motion.normal,
      curve: Motion.curve,
      alignment: Alignment.topCenter,
      child: AnimatedSwitcher(
        duration: Motion.normal,
        layoutBuilder: (current, previous) => Stack(alignment: Alignment.topCenter, children: [
          // The outgoing state fades without holding on to its height.
          for (final p in previous) Positioned(top: 0, left: 0, right: 0, child: p),
          ?current,
        ]),
        child: KeyedSubtree(
          key: ValueKey(now),
          child: switch (now) {
            _Now.off => const _Off(),
            _Now.paused => const _Line(
                title: 'Location is off',
                message: 'Turn it back on and detection carries on by itself.',
                color: AppColors.gold,
              ),
            _Now.waiting => const _Line(title: 'Ready', message: 'Your next trip is noticed by itself.'),
            _Now.detecting =>
              const _Line(title: 'Movement noticed', message: 'Checking whether this is a trip…', active: true),
            _Now.travelling => const _Travelling(),
          },
        ),
      ),
    );
  }
}

class _Line extends StatelessWidget {
  const _Line({required this.title, required this.message, this.active = false, this.color = AppColors.accent});
  final String title;
  final String message;
  final bool active;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Panel(
      padding: const EdgeInsets.symmetric(horizontal: Gaps.l, vertical: 14),
      child: Row(children: [
        PulsingDot(active: active, color: color),
        const SizedBox(width: Gaps.m),
        Expanded(
          child: Text.rich(TextSpan(children: [
            TextSpan(text: title, style: text.titleMedium),
            TextSpan(text: '  $message', style: text.bodySmall),
          ])),
        ),
      ]),
    );
  }
}

class _Travelling extends StatelessWidget {
  const _Travelling();

  @override
  Widget build(BuildContext context) => Panel(
        padding: EdgeInsets.zero,
        onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const LiveTripScreen())),
        child: const Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          SizedBox(height: 184, child: IgnorePointer(child: LiveTripMap(interactive: false))),
          Divider(),
          Padding(padding: EdgeInsets.all(Gaps.l), child: LiveTripFigures()),
        ]),
      );
}

class _Off extends ConsumerStatefulWidget {
  const _Off();

  @override
  ConsumerState<_Off> createState() => _OffState();
}

class _OffState extends ConsumerState<_Off> {
  bool _busy = false;

  Future<void> _fix(TrackingProblem? problem) async {
    HapticFeedback.selectionClick();
    final open = problem?.open;
    if (open != null) return open();
    setState(() => _busy = true);
    try {
      await ref.read(trackingProvider.notifier).enable();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final problem = TrackingProblem.of(
      ref.watch(trackingProvider.select((t) => t.permission)),
      () => ref.read(trackingServiceProvider),
    );
    return Panel(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Trip detection is off', style: text.titleMedium),
        const SizedBox(height: Gaps.xs),
        Text(
          problem?.message ?? 'Turn it on and your trips are written down by themselves.',
          style: text.bodyMedium?.copyWith(color: AppColors.muted),
        ),
        const SizedBox(height: Gaps.l),
        FilledButton(
          onPressed: _busy ? null : () => _fix(problem),
          child: BusyLabel(problem?.button ?? 'Turn on detection', busy: _busy),
        ),
      ]),
    );
  }
}
