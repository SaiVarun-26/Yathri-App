import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../domain/district.dart';
import '../domain/district_traffic.dart';
import '../domain/report_tables.dart';
import '../providers/admin_providers.dart';
import '../services/report_export.dart';
import 'portal_theme.dart';
import 'widgets/portal_widgets.dart';

/// Today at a glance. Always live and never filtered, so it means the same
/// thing whoever is looking at it.
class PortalHomePage extends ConsumerWidget {
  const PortalHomePage({super.key, required this.onOpenDistrict});
  final ValueChanged<District> onOpenDistrict;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final overview = ref.watch(dailyOverviewProvider).value;
    if (overview == null) return const Center(child: CircularProgressIndicator());
    final now = ref.watch(portalHourProvider);
    final phones = ref.watch(activePhonesProvider).value ?? const {};
    final today = overview.today;
    final before = overview.yesterday;
    final worst = overview.mostCongested;
    final onDuty = ref.watch(districtTodayProvider);

    int? activeOn(int back) {
      final n = phones[DateTime(now.year, now.month, now.day - back)] ?? 0;
      return n < 5 ? null : n;
    }

    return PortalPage(name: 'home', children: [
      Text(DateFormat('EEEE d MMMM').format(now), style: theme.textTheme.headlineMedium),
      const SizedBox(height: 2),
      Text('Trips that started up to ${hourLabel(now.hour + 1)}, compared with yesterday over the same hours.',
          style: theme.textTheme.bodySmall),
      const SizedBox(height: 14),
      PortalPanel(
        child: PortalFigures(minWidth: 190, children: [
          PortalFigure(
            value: today.hasData ? formatCount(today.trips) : 'Under 5',
            label: 'Total trips today',
            note: _change(today.trips.toDouble(), before.trips.toDouble()),
          ),
          PortalFigure(
            value: activeOn(0) == null ? 'Under 5' : formatCount(activeOn(0)!),
            label: 'Active users today',
            note: 'Phones that shared a trip. ${activeOn(1) == null ? '' : 'All of yesterday: ${formatCount(activeOn(1)!)}'}'
                .trim(),
          ),
          PortalFigure(
            value: today.delay == null ? '–' : '${(today.delay! * 100).round()}',
            label: 'Congestion index',
            colour: today.delay == null ? null : PortalColors.congestion(CongestionLevel.of(today.delay!)),
            note: today.delay == null
                ? 'Too few road trips'
                : 'Road trips take ${(today.delay! * 100).round()}% longer than on a clear road',
          ),
          PortalFigure(
            value: today.speedKmh == null ? '–' : '${today.speedKmh!.round()} km/h',
            label: 'Average travel speed',
            note: _change(today.speedKmh, before.speedKmh) ?? 'On the road, door to door',
          ),
          PortalFigure(
            value: minutesText(today.avgMinutes),
            label: 'Average trip duration',
            note: _change(today.avgMinutes, before.avgMinutes),
          ),
          PortalFigure(
            value: overview.peakHour == null ? '–' : '${hourLabel(overview.peakHour!)} to ${hourLabel(overview.peakHour! + 1)}',
            label: 'Peak travel hour',
            note: overview.peakHour == null ? null : '${formatCount(overview.hourlyToday[overview.peakHour!])} trips started',
          ),
          PortalFigure(
            value: worst?.district.name ?? '–',
            label: 'Most congested district',
            colour: PortalColors.congestion(worst?.level),
            note: worst == null ? 'Too few road trips' : '${percentText(worst.delay, plus: true)} travel time',
          ),
          PortalFigure(
            value: co2Text(today.co2Kg),
            label: 'CO₂ estimate',
            note: _change(today.co2Kg, before.co2Kg) ?? 'From average emissions per km',
          ),
        ]),
      ),
      const PortalHeading('Today and yesterday', note: 'Trips by the hour they started. The pale bars are yesterday.'),
      PortalPanel(
        child: HourChart(
          hourly: overview.hourlyToday,
          before: overview.hourlyYesterday,
          peaks: [?overview.peakHour],
          height: 150,
        ),
      ),
      const PortalHeading('Last 7 days', note: 'Total trips each day. Today is still counting.'),
      PortalPanel(
        child: PortalBars(
          showValues: true,
          height: 100,
          bars: [
            for (final (day, trips) in overview.lastDays)
              PortalBar(
                DateFormat('EEE').format(day),
                trips,
                '${DateFormat('EEE d MMM').format(day)}: ${trips == 0 ? 'fewer than 5' : formatCount(trips)} trips',
              ),
          ],
        ),
      ),
      const PortalHeading('Busiest districts today', note: 'Select one to see its heatmap.'),
      PortalPanel(
        padding: EdgeInsets.zero,
        child: _Busiest(today: onDuty, onOpen: onOpenDistrict),
      ),
    ]);
  }

  /// "12% more than yesterday". Null when either side has too few trips.
  static String? _change(double? now, double? before) {
    if (now == null || before == null || now <= 0 || before <= 0) return null;
    final pct = ((now - before) / before * 100).round();
    if (pct.abs() < 2) return 'Same as yesterday';
    return '${pct.abs()}% ${pct > 0 ? 'more' : 'less'} than yesterday';
  }
}

class _Busiest extends StatelessWidget {
  const _Busiest({required this.today, required this.onOpen});
  final Map<District, int> today;
  final ValueChanged<District> onOpen;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final top = [
      for (final e in today.entries)
        if (e.value > 0) e,
    ]..sort((a, b) => b.value.compareTo(a.value));
    if (top.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: Text('No district has 5 or more trips yet today.', style: theme.textTheme.bodyMedium),
      );
    }
    return Column(children: [
      for (final e in top.take(6))
        InkWell(
          onTap: () => onOpen(e.key),
          child: Container(
            constraints: const BoxConstraints(minHeight: 44),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: PortalColors.line))),
            child: Row(children: [
              Expanded(child: Text(e.key.name, style: theme.textTheme.titleMedium)),
              const SizedBox(width: 12),
              Text('${formatCount(e.value)} trips', style: theme.textTheme.labelLarge),
              const SizedBox(width: 4),
              const Icon(Icons.chevron_right_rounded, size: 18, color: PortalColors.inkMuted),
            ]),
          ),
        ),
    ]);
  }
}
