import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../trips/presentation/mode_visuals.dart';
import '../../domain/area_traffic.dart';
import '../../domain/region.dart';
import '../../domain/region_config.dart';
import '../../domain/travel_totals.dart';
import '../../providers/admin_providers.dart';
import '../../services/report_export.dart';
import '../portal_theme.dart';
import 'area_hover_card.dart';
import 'portal_charts.dart';
import 'portal_widgets.dart';

/// Figures beside the map: every area inside the open one, or the smallest
/// areas in detail.
class TrafficPanel extends ConsumerWidget {
  const TrafficPanel({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final area = ref.watch(selectedAreaProvider);
    final closest = area != null && ref.watch(regionProvider).childrenOf(area).isEmpty;
    return AnimatedSwitcher(
      duration: Motion.of(context, Motion.page),
      switchInCurve: Motion.curve,
      layoutBuilder: (current, previous) => Stack(
        fit: StackFit.expand,
        children: [...previous, ?current],
      ),
      child: ColoredBox(
        key: ValueKey(area?.id),
        color: PortalColors.surface,
        child: closest ? _AreaPanel(area: area) : _OverviewPanel(inside: area),
      ),
    );
  }
}

/// A part of the panel, set apart by a line above it.
class PanelSection extends StatelessWidget {
  const PanelSection({super.key, required this.title, this.note, this.flush = false, this.child});
  final String title;
  final String? note;

  /// For rows that run to the edges of the panel.
  final bool flush;

  /// Null when the rows follow as items of the list the section is in.
  final Widget? child;

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(top: Gap.x3),
        padding: const EdgeInsets.only(top: Gap.x2),
        decoration: const BoxDecoration(border: Border(top: BorderSide(color: PortalColors.line))),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Gap.x2),
            child: PortalHeading(title, note: note),
          ),
          const SizedBox(height: Gap.x1),
          if (child != null) Padding(padding: EdgeInsets.symmetric(horizontal: flush ? 0 : Gap.x2), child: child),
        ]),
      );
}

/// Where the panel is: the way back up, the name and how heavy traffic is.
class _PanelTitle extends ConsumerWidget {
  const _PanelTitle({required this.area, required this.trips, required this.level});
  final Area? area;
  final int trips;
  final CongestionLevel? level;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final region = ref.watch(regionProvider);
    final from = area;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (from != null)
        TextButton.icon(
          style: TextButton.styleFrom(padding: const EdgeInsets.only(right: Gap.x1)),
          onPressed: () => ref.read(selectedAreaProvider.notifier).select(from.parent),
          icon: const Icon(Icons.arrow_back_rounded, size: 16),
          label: Text(from.parent?.name ?? region.name),
        ),
      Row(children: [
        Expanded(child: Text(from?.name ?? region.name, style: theme.textTheme.titleLarge)),
        if (level != null) CongestionTag(level),
      ]),
      const SizedBox(height: Gap.x1),
      Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
        Flexible(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Count(
              trips < 5 ? null : trips,
              (n) => region.config.count(n.round()),
              missing: 'Under 5',
              style: theme.textTheme.displaySmall,
            ),
          ),
        ),
        const SizedBox(width: Gap.x1),
        Text('trips', style: theme.textTheme.bodyMedium?.copyWith(color: PortalColors.inkMuted)),
      ]),
    ]);
  }
}

/// Speed, delay and time for one place, a line each.
List<Widget> _travelRows(RegionConfig region, TravelTotals t) => [
      SummaryRow(
        label: 'Average road speed',
        value: Count(t.speedKmh, (n) => region.speed(n.toDouble())),
      ),
      SummaryRow(
        label: 'Extra travel time',
        value: Count(t.delay, (n) => '+${(n * 100).round()}%'),
        level: t.delay == null ? null : CongestionLevel.of(t.delay!),
        meaning: 'How much longer road trips take than on a clear road',
      ),
      SummaryRow(label: 'Average travel time', value: Text(minutesText(t.avgMinutes))),
    ];

/// The whole region, or an area with smaller ones inside it.
class _OverviewPanel extends ConsumerWidget {
  const _OverviewPanel({required this.inside});
  final Area? inside;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final region = ref.watch(regionProvider);
    final level = region.levelInside(inside);
    final next = region.config.levels.elementAtOrNull(inside == null ? 1 : inside!.level + 2);
    final areas = ref.watch(areaTrafficProvider(inside));
    final trips = ref.watch(tripsInProvider(inside));
    final totals = TravelTotals.of(trips, ref.watch(congestionModelProvider));
    final visible = areas.where((c) => c.hasData).toList();
    final hidden = areas.where((c) => !c.hasData).map((c) => c.area.name).toList();
    final own = inside == null
        ? null
        : ref.watch(areaTrafficProvider(inside!.parent)).where((a) => a.area == inside).firstOrNull;
    final most = visible.isEmpty ? 1 : visible.first.trips;

    return ListView(
      key: PageStorageKey('portal-overview-${inside?.id}'),
      padding: const EdgeInsets.symmetric(vertical: Gap.x2),
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: Gap.x2),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            _PanelTitle(area: inside, trips: trips.length, level: null),
            const SizedBox(height: Gap.x1),
            ..._travelRows(region.config, totals),
            if (own != null)
              SummaryRow(
                label: 'Population movement',
                value: Text(movementText(context, own)),
                meaning: 'Trips that cross the ${region.config.levels[own.area.level].one} border',
              ),
            SummaryRow(label: '${level.titleMany} with data', value: Text('${visible.length} of ${areas.length}')),
          ]),
        ),
        PanelSection(
          title: level.titleMany,
          note: 'Select one to see its ${next?.many ?? 'heatmap'}.',
        ),
        // Only those in view are built.
        for (final c in visible) _AreaRow(key: ValueKey(c.area.id), traffic: c, most: most),
        if (hidden.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(Gap.x2, Gap.x2, Gap.x2, 0),
            child: Text(
              'Hidden, with fewer than 5 trips: ${hidden.join(', ')}.',
              style: theme.textTheme.bodySmall,
            ),
          ),
      ],
    );
  }
}

class _AreaRow extends ConsumerWidget {
  const _AreaRow({super.key, required this.traffic, required this.most});
  final AreaTraffic traffic;

  /// Trips in the busiest area of the list.
  final int most;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final t = traffic;
    final hovered = ref.watch(hoveredAreaProvider.select((c) => c == t.area));
    final large = MediaQuery.textScalerOf(context).scale(10) > 14;
    final bar = Align(
      alignment: Alignment.centerLeft,
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: t.trips / math.max(1, most)),
        duration: Motion.of(context, Motion.data),
        curve: Curves.easeOutCubic,
        builder: (_, v, _) => FractionallySizedBox(
          widthFactor: v,
          child: Container(height: 2, color: PortalColors.mark),
        ),
      ),
    );
    return InkWell(
      onTap: () {
        ref.read(hoveredAreaProvider.notifier).clear(t.area);
        ref.read(selectedAreaProvider.notifier).select(t.area);
      },
      onHover: (over) {
        final notifier = ref.read(hoveredAreaProvider.notifier);
        over ? notifier.set(t.area) : notifier.clear(t.area);
      },
      child: AnimatedContainer(
        duration: Motion.of(context, Motion.hover),
        curve: Motion.curve,
        color: PortalColors.canvas.withValues(alpha: hovered ? 1 : 0),
        padding: const EdgeInsets.symmetric(horizontal: Gap.x2, vertical: Gap.x1),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(child: Text(t.area.name, style: theme.textTheme.titleSmall)),
            const SizedBox(width: Gap.x1),
            Text(formatCount(context, t.trips), style: theme.textTheme.labelLarge),
          ]),
          const SizedBox(height: Gap.half),
          // Large text leaves no room for the bar on the same line.
          if (large) ...[
            bar,
            const SizedBox(height: Gap.half),
          ],
          Row(children: [
            if (large)
              Expanded(child: CongestionTag(t.level))
            else ...[
              Expanded(child: bar),
              const SizedBox(width: Gap.x2),
              CongestionTag(t.level),
            ],
            const SizedBox(width: Gap.x2),
            Text(
              t.avgSpeedKmh == null ? '–' : regionConfigOf(context).speed(t.avgSpeedKmh!),
              style: theme.textTheme.bodySmall,
            ),
          ]),
        ]),
      ),
    );
  }
}

class _AreaPanel extends ConsumerWidget {
  const _AreaPanel({required this.area});
  final Area area;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final region = ref.watch(regionProvider);
    final t = ref.watch(areaTrafficProvider(area.parent)).firstWhere((c) => c.area == area);
    final detail = ref.watch(areaDetailProvider(area));
    final hours = ref.watch(dayHoursProvider(area));
    final modes = detail.summary.modeShare.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    final net = t.netMovement;

    return ListView(
      padding: const EdgeInsets.symmetric(vertical: Gap.x2),
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: Gap.x2),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            _PanelTitle(area: area, trips: t.trips, level: t.level),
            const SizedBox(height: Gap.x1),
            if (!t.hasData)
              Text(
                'Fewer than 5 trips match these filters, so nothing is shown. Try a longer period or a different time.',
                style: theme.textTheme.bodyMedium,
              )
            else ...[
              ..._travelRows(region.config, t.totals),
              SummaryRow(
                label: 'Net arrivals',
                value: Text(net == null ? '–' : '${net > 0 ? '+' : net < 0 ? '−' : ''}${formatCount(context, net.abs())}'),
              ),
              SummaryRow(
                label: 'Population movement',
                value: Text(movementText(context, t)),
                meaning: 'Trips that cross the ${region.config.levels[area.level].one} border',
              ),
            ],
          ]),
        ),
        if (t.hasData) ...[
          PanelSection(
            title: 'Trips by hour',
            child: HourChart(hourly: hours.hourly, peaks: hours.marked, height: 104),
          ),
          PanelSection(
            title: 'How people travel',
            child: Column(children: [
              for (final m in modes.take(6))
                BarRow(
                  icon: m.key.icon,
                  label: m.key.label,
                  share: m.value / modes.first.value,
                  value: percentText(m.value),
                ),
            ]),
          ),
          PanelSection(
            title: 'Busiest areas',
            note: detail.heat.isEmpty ? 'No area has 5 or more trips.' : 'Trips that start or end in each 1 km area.',
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              for (final cell in detail.heat.take(8))
                BarRow(
                  label: region.nameOf(cell.zone),
                  share: cell.weight / detail.heat.first.weight,
                  value: formatCount(context, cell.weight),
                ),
              const SizedBox(height: Gap.x2),
              Text(
                'Areas are about 1 km wide, the finest detail FlowAtlas collects. Routes and exact locations never leave a phone.',
                style: theme.textTheme.bodySmall,
              ),
            ]),
          ),
        ],
      ],
    );
  }
}
