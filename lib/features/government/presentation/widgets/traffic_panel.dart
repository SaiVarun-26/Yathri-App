import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../trips/presentation/mode_visuals.dart';
import '../../domain/city_traffic.dart';
import '../../domain/tamil_nadu.dart';
import '../../providers/admin_providers.dart';
import '../portal_theme.dart';
import 'city_hover_card.dart';
import 'portal_widgets.dart';

/// Figures beside the map: every city for the state, or one city in detail.
class TrafficPanel extends ConsumerWidget {
  const TrafficPanel({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final city = ref.watch(selectedCityProvider);
    return ColoredBox(
      color: PortalColors.surface,
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 260),
        switchInCurve: Curves.easeOut,
        layoutBuilder: (current, previous) => Stack(
          fit: StackFit.expand,
          children: [...previous, ?current],
        ),
        child: city == null
            ? const _StatePanel(key: ValueKey('state'))
            : _CityPanel(key: ValueKey(city.id), city: city),
      ),
    );
  }
}

class _StatePanel extends ConsumerWidget {
  const _StatePanel({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final cities = ref.watch(cityTrafficProvider);
    final trips = ref.watch(filteredTripsProvider).value ?? const [];
    final model = ref.watch(congestionModelProvider);
    final visible = cities.where((c) => c.hasData).toList();
    final hidden = cities.where((c) => !c.hasData).map((c) => c.city.name).toList();
    final delay = model.delay(trips);
    final speed = CongestionModel.averageKmh(trips);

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
              PortalFigure(value: '${visible.length} of ${cities.length}', label: 'Cities with data'),
            ]),
            const PortalHeading('Cities', note: 'Select a city to see its heatmap.'),
          ]),
        ),
        for (final c in visible) _CityRow(traffic: c),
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

class _CityRow extends ConsumerWidget {
  const _CityRow({required this.traffic});
  final CityTraffic traffic;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final t = traffic;
    final hovered = ref.watch(hoveredCityProvider.select((c) => c == t.city));
    return Material(
      color: hovered ? PortalColors.hover : Colors.transparent,
      child: InkWell(
        onTap: () {
          ref.read(hoveredCityProvider.notifier).clear(t.city);
          ref.read(selectedCityProvider.notifier).select(t.city);
        },
        onHover: (over) {
          final notifier = ref.read(hoveredCityProvider.notifier);
          over ? notifier.set(t.city) : notifier.clear(t.city);
        },
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: PortalColors.line))),
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(t.city.name, style: theme.textTheme.titleMedium),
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

class _CityPanel extends ConsumerWidget {
  const _CityPanel({super.key, required this.city});
  final City city;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final t = ref.watch(cityTrafficProvider).firstWhere((c) => c.city == city);
    final detail = ref.watch(cityDetailProvider(city));
    final modes = detail.summary.modeShare.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    final net = t.netMovement;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            style: TextButton.styleFrom(padding: const EdgeInsets.only(right: 8)),
            onPressed: () => ref.read(selectedCityProvider.notifier).select(null),
            icon: const Icon(Icons.arrow_back_rounded, size: 18),
            label: const Text('Tamil Nadu'),
          ),
        ),
        Text(city.name, style: theme.textTheme.headlineMedium),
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
            PortalFigure(
              value: net == null ? '–' : '${net > 0 ? '+' : net < 0 ? '−' : ''}${formatCount(net.abs())}',
              label: 'Net arrivals',
            ),
          ]),
          const PortalHeading('Population movement'),
          Text('${movementText(t)}, counting trips that cross the city limit.', style: theme.textTheme.bodyMedium),
          const PortalHeading('Trips by hour'),
          HourChart(hourly: detail.summary.hourly, peaks: detail.summary.peakHours, height: 90),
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
                    color: PortalColors.density(math.sqrt(cell.weight / detail.heat.first.weight)),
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
