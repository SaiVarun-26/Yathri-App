import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../trips/presentation/mode_visuals.dart';
import '../../domain/district.dart';
import '../../domain/district_traffic.dart';
import '../../domain/tamil_nadu.dart';
import '../../domain/travel_totals.dart';
import '../../providers/admin_providers.dart';
import '../../services/report_export.dart';
import '../portal_theme.dart';
import 'district_hover_card.dart';
import 'portal_widgets.dart';

/// Figures beside the map: every district for the state, or one in detail.
class TrafficPanel extends ConsumerWidget {
  const TrafficPanel({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final district = ref.watch(selectedDistrictProvider);
    return ColoredBox(
      color: PortalColors.surface,
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 260),
        switchInCurve: Curves.easeOut,
        layoutBuilder: (current, previous) => Stack(
          fit: StackFit.expand,
          children: [...previous, ?current],
        ),
        child: district == null
            ? const _StatePanel(key: ValueKey('state'))
            : _DistrictPanel(key: ValueKey(district.id), district: district),
      ),
    );
  }
}

class _StatePanel extends ConsumerWidget {
  const _StatePanel({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final districts = ref.watch(districtTrafficProvider);
    final trips = ref.watch(filteredTripsProvider).value ?? const [];
    final totals = TravelTotals.of(trips, ref.watch(congestionModelProvider));
    final visible = districts.where((c) => c.hasData).toList();
    final hidden = districts.where((c) => !c.hasData).map((c) => c.district.name).toList();
    final delay = totals.delay;
    final speed = totals.speedKmh;

    return ListView(
      key: const PageStorageKey('portal-state'),
      padding: const EdgeInsets.symmetric(vertical: 16),
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Tamil Nadu', style: theme.textTheme.headlineMedium),
            const SizedBox(height: 16),
            PortalFigures(minWidth: 124, children: [
              PortalFigure(value: trips.length < 5 ? 'Under 5' : formatCount(trips.length), label: 'Trips'),
              PortalFigure(value: speed == null ? '–' : '${speed.round()} km/h', label: 'Average road speed'),
              PortalFigure(
                value: delay == null ? '–' : '+${(delay * 100).round()}%',
                label: 'Extra travel time',
                colour: PortalColors.congestion(delay == null ? null : CongestionLevel.of(delay)),
              ),
              PortalFigure(value: minutesText(totals.avgMinutes), label: 'Average travel time'),
              PortalFigure(value: '${visible.length} of ${districts.length}', label: 'Districts with data'),
            ]),
            const PortalHeading('Districts', note: 'Select one to see its heatmap.'),
          ]),
        ),
        for (final c in visible) _DistrictRow(traffic: c),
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

class _DistrictRow extends ConsumerWidget {
  const _DistrictRow({required this.traffic});
  final DistrictTraffic traffic;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final t = traffic;
    final hovered = ref.watch(hoveredDistrictProvider.select((c) => c == t.district));
    return Material(
      color: hovered ? PortalColors.hover : Colors.transparent,
      child: InkWell(
        onTap: () {
          ref.read(hoveredDistrictProvider.notifier).clear(t.district);
          ref.read(selectedDistrictProvider.notifier).select(t.district);
        },
        onHover: (over) {
          final notifier = ref.read(hoveredDistrictProvider.notifier);
          over ? notifier.set(t.district) : notifier.clear(t.district);
        },
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: PortalColors.line))),
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(t.district.name, style: theme.textTheme.titleMedium),
                const SizedBox(height: 2),
                CongestionTag(t.level),
              ]),
            ),
            const SizedBox(width: 12),
            Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Text('${formatCount(t.trips)} trips', style: theme.textTheme.labelLarge),
              const SizedBox(height: 2),
              Text(
                t.avgSpeedKmh == null ? 'Speed not known' : '${t.avgSpeedKmh!.round()} km/h',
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

class _DistrictPanel extends ConsumerWidget {
  const _DistrictPanel({super.key, required this.district});
  final District district;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final t = ref.watch(districtTrafficProvider).firstWhere((c) => c.district == district);
    final detail = ref.watch(districtDetailProvider(district));
    final hours = ref.watch(dayHoursProvider(district));
    final modes = detail.summary.modeShare.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    final net = t.netMovement;
    final scale = math.max(1, ref.watch(mapScaleProvider));

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            style: TextButton.styleFrom(padding: const EdgeInsets.only(right: 8)),
            onPressed: () => ref.read(selectedDistrictProvider.notifier).select(null),
            icon: const Icon(Icons.arrow_back_rounded, size: 18),
            label: const Text('Tamil Nadu'),
          ),
        ),
        Text(district.name, style: theme.textTheme.headlineMedium),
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
            PortalFigure(value: formatCount(t.trips), label: 'Trips'),
            PortalFigure(
              value: t.avgSpeedKmh == null ? '–' : '${t.avgSpeedKmh!.round()} km/h',
              label: 'Average road speed',
            ),
            PortalFigure(
              value: t.delay == null ? '–' : '+${(t.delay! * 100).round()}%',
              label: 'Extra travel time',
              colour: PortalColors.congestion(t.level),
            ),
            PortalFigure(value: minutesText(t.avgMinutes), label: 'Average travel time'),
            PortalFigure(
              value: net == null ? '–' : '${net > 0 ? '+' : net < 0 ? '−' : ''}${formatCount(net.abs())}',
              label: 'Net arrivals',
            ),
          ]),
          const PortalHeading('Population movement'),
          Text('${movementText(t)}, counting trips that cross the district border.', style: theme.textTheme.bodyMedium),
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
                Expanded(child: Text(TamilNadu.nameOf(cell.zone), style: theme.textTheme.bodyMedium)),
                const SizedBox(width: 8),
                Text(formatCount(cell.weight), style: theme.textTheme.labelLarge),
              ]),
            ),
          const SizedBox(height: 16),
          Text(
            'Areas are about 1 km wide, the finest detail Yathri collects. Routes and exact locations never leave a phone.',
            style: theme.textTheme.bodySmall,
          ),
        ],
      ],
    );
  }
}
