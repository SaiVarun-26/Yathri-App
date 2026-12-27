import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../trips/presentation/mode_visuals.dart';
import '../../domain/area_traffic.dart';
import '../../domain/region.dart';
import '../../domain/travel_totals.dart';
import '../../providers/admin_providers.dart';
import '../../services/report_export.dart';
import '../portal_theme.dart';
import 'area_hover_card.dart';
import 'portal_widgets.dart';

/// Figures beside the map: every area inside the open one, or the smallest
/// areas in detail.
class TrafficPanel extends ConsumerWidget {
  const TrafficPanel({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final area = ref.watch(selectedAreaProvider);
    final closest = area != null && ref.watch(regionProvider).childrenOf(area).isEmpty;
    return ColoredBox(
      color: PortalColors.surface,
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 260),
        switchInCurve: Curves.easeOut,
        layoutBuilder: (current, previous) => Stack(
          fit: StackFit.expand,
          children: [...previous, ?current],
        ),
        child: closest
            ? _AreaPanel(key: ValueKey(area.id), area: area)
            : _OverviewPanel(key: ValueKey(area?.id), inside: area),
      ),
    );
  }
}

/// Goes one level up from [from].
class _BackButton extends ConsumerWidget {
  const _BackButton(this.from);
  final Area from;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          style: TextButton.styleFrom(padding: const EdgeInsets.only(right: 8)),
          onPressed: () => ref.read(selectedAreaProvider.notifier).select(from.parent),
          icon: const Icon(Icons.arrow_back_rounded, size: 18),
          label: Text(from.parent?.name ?? ref.watch(regionProvider).name),
        ),
      );
}

/// The whole region, or an area with smaller ones inside it.
class _OverviewPanel extends ConsumerWidget {
  const _OverviewPanel({super.key, required this.inside});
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
    final delay = totals.delay;
    final speed = totals.speedKmh;

    return ListView(
      key: PageStorageKey('portal-overview-${inside?.id}'),
      padding: const EdgeInsets.symmetric(vertical: 16),
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (inside != null) _BackButton(inside!),
            Text(inside?.name ?? region.name, style: theme.textTheme.headlineMedium),
            const SizedBox(height: 16),
            PortalFigures(minWidth: 124, children: [
              PortalFigure(value: trips.length < 5 ? 'Under 5' : formatCount(context, trips.length), label: 'Trips'),
              PortalFigure(value: speed == null ? '–' : region.config.speed(speed), label: 'Average road speed'),
              PortalFigure(
                value: delay == null ? '–' : '+${(delay * 100).round()}%',
                label: 'Extra travel time',
                colour: PortalColors.congestion(delay == null ? null : CongestionLevel.of(delay)),
              ),
              PortalFigure(value: minutesText(totals.avgMinutes), label: 'Average travel time'),
              PortalFigure(value: '${visible.length} of ${areas.length}', label: '${level.titleMany} with data'),
            ]),
            PortalHeading(
              level.titleMany,
              note: 'Select one to see its ${next?.many ?? 'heatmap'}.',
            ),
          ]),
        ),
        for (final c in visible) _AreaRow(traffic: c),
        if (hidden.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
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
  const _AreaRow({required this.traffic});
  final AreaTraffic traffic;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final t = traffic;
    final hovered = ref.watch(hoveredAreaProvider.select((c) => c == t.area));
    return Material(
      color: hovered ? PortalColors.hover : Colors.transparent,
      child: InkWell(
        onTap: () {
          ref.read(hoveredAreaProvider.notifier).clear(t.area);
          ref.read(selectedAreaProvider.notifier).select(t.area);
        },
        onHover: (over) {
          final notifier = ref.read(hoveredAreaProvider.notifier);
          over ? notifier.set(t.area) : notifier.clear(t.area);
        },
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: PortalColors.line))),
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(t.area.name, style: theme.textTheme.titleMedium),
                const SizedBox(height: 2),
                CongestionTag(t.level),
              ]),
            ),
            const SizedBox(width: 12),
            Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Text('${formatCount(context, t.trips)} trips', style: theme.textTheme.labelLarge),
              const SizedBox(height: 2),
              Text(
                t.avgSpeedKmh == null ? 'Speed not known' : regionConfigOf(context).speed(t.avgSpeedKmh!),
                style: theme.textTheme.bodySmall,
              ),
            ]),
            const SizedBox(width: 4),
            const Icon(Icons.chevron_right_rounded, size: 18, color: PortalColors.inkMuted),
          ]),
        ),
      ),
    );
  }
}

class _AreaPanel extends ConsumerWidget {
  const _AreaPanel({super.key, required this.area});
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
    final scale = math.max(1, ref.watch(mapScaleProvider));

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _BackButton(area),
        Text(area.name, style: theme.textTheme.headlineMedium),
        const SizedBox(height: 4),
        CongestionTag(t.level),
        const SizedBox(height: 16),
        if (!t.hasData)
          Text(
            'Fewer than 5 trips match these filters, so nothing is shown. Try a longer period or a different time.',
            style: theme.textTheme.bodyMedium,
          )
        else ...[
          PortalFigures(minWidth: 124, children: [
            PortalFigure(value: formatCount(context, t.trips), label: 'Trips'),
            PortalFigure(
              value: t.avgSpeedKmh == null ? '–' : region.config.speed(t.avgSpeedKmh!),
              label: 'Average road speed',
            ),
            PortalFigure(
              value: t.delay == null ? '–' : '+${(t.delay! * 100).round()}%',
              label: 'Extra travel time',
              colour: PortalColors.congestion(t.level),
            ),
            PortalFigure(value: minutesText(t.avgMinutes), label: 'Average travel time'),
            PortalFigure(
              value: net == null ? '–' : '${net > 0 ? '+' : net < 0 ? '−' : ''}${formatCount(context, net.abs())}',
              label: 'Net arrivals',
            ),
          ]),
          const PortalHeading('Population movement'),
          Text('${movementText(context, t)}, counting trips that cross the ${region.config.levels[area.level].one} border.', style: theme.textTheme.bodyMedium),
          const PortalHeading('Trips by hour'),
          HourChart(hourly: hours.hourly, peaks: hours.marked, height: 90),
          const PortalHeading('How people travel'),
          for (final m in modes.take(6)) ShareRow(icon: m.key.icon, label: m.key.label, share: m.value),
          PortalHeading(
            'Busiest areas',
            note: detail.heat.isEmpty ? 'No area has 5 or more trips.' : 'Trips that start or end in each 1 km area.',
          ),
          for (final cell in detail.heat.take(8))
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Row(children: [
                Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(
                    color: PortalColors.density(math.sqrt(cell.weight / scale)),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(child: Text(region.nameOf(cell.zone), style: theme.textTheme.bodyMedium)),
                const SizedBox(width: 8),
                Text(formatCount(context, cell.weight), style: theme.textTheme.labelLarge),
              ]),
            ),
          const SizedBox(height: 16),
          Text(
            'Areas are about 1 km wide, the finest detail FlowAtlas collects. Routes and exact locations never leave a phone.',
            style: theme.textTheme.bodySmall,
          ),
        ],
      ],
    );
  }
}
