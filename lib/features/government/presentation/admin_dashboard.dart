import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/widgets/common_widgets.dart';
import '../../trips/domain/transport_mode.dart';
import '../../trips/presentation/mode_visuals.dart';
import '../domain/city_traffic.dart';
import '../domain/mobility_analytics.dart';
import '../domain/tamil_nadu.dart';
import '../providers/admin_providers.dart';
import 'advisories_page.dart';
import 'portal_theme.dart';
import 'traffic_map_page.dart';
import 'widgets/city_hover_card.dart';
import 'widgets/filter_bar.dart';
import 'widgets/portal_widgets.dart';

enum _Section {
  map('Traffic map', 'Map', Icons.map_outlined),
  overview('Overview', 'Overview', Icons.insert_chart_outlined_rounded),
  flows('Origin–Destination', 'Flows', Icons.compare_arrows_rounded),
  transit('Tourism & Transit', 'Transit', Icons.directions_bus_outlined),
  actions('Recommendations', 'Actions', Icons.checklist_rounded),
  advisories('Public advisories', 'Advisories', Icons.campaign_outlined);

  const _Section(this.title, this.shortTitle, this.icon);
  final String title;
  final String shortTitle;
  final IconData icon;

  /// Advisories are written, not analysed, so the traffic filters don't apply.
  bool get filtered => this != advisories;
}

/// Government mobility portal. Shipped as a separate entry point
/// (`lib/admin_main.dart`) so none of this code is in the citizen app.
class AdminDashboard extends ConsumerStatefulWidget {
  const AdminDashboard({super.key, this.account, this.onLeave});

  /// Email of the signed-in officer, if any.
  final String? account;

  /// Signs out, or leaves sample data.
  final VoidCallback? onLeave;

  @override
  ConsumerState<AdminDashboard> createState() => _AdminDashboardState();
}

class _AdminDashboardState extends ConsumerState<AdminDashboard> {
  _Section _section = _Section.map;

  void _open(_Section s) => setState(() => _section = s);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final demo = ref.watch(adminDemoModeProvider);
    final size = MediaQuery.sizeOf(context);
    final rail = size.width >= 720;
    // A rail of six labelled entries needs height; landscape phones scroll it.
    final body = _section == _Section.advisories ? const AdvisoriesPage() : _analytics();

    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 52,
        title: Text.rich(
          TextSpan(children: [
            const TextSpan(text: 'Yathri', style: TextStyle(fontWeight: FontWeight.w700)),
            TextSpan(
              text: '  ${_section.title}',
              style: TextStyle(color: PortalColors.inkMuted, fontWeight: FontWeight.w500),
            ),
          ]),
          style: theme.textTheme.titleLarge,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          if (demo)
            const Padding(
              padding: EdgeInsets.only(right: 8),
              child: Center(child: Pill('Sample data', color: Color(0xFF8E3A1B), background: Color(0xFFF6E2D6))),
            ),
          if (widget.onLeave != null) _AccountMenu(account: widget.account, demo: demo, onLeave: widget.onLeave!),
          const SizedBox(width: 8),
        ],
      ),
      drawer: rail ? null : _NavigationDrawer(current: _section, onSelected: _open),
      body: SafeArea(
        child: Row(children: [
          if (rail) ...[
            _Rail(current: _section, onSelected: _open),
            const VerticalDivider(width: 1),
          ],
          Expanded(
            child: Column(children: [
              if (_section.filtered) const TrafficFilterBar(),
              Expanded(child: body),
              const _StatusBar(),
            ]),
          ),
        ]),
      ),
    );
  }

  Widget _analytics() {
    final summary = ref.watch(mobilitySummaryProvider);
    if (summary.hasError && !summary.hasValue) {
      return Center(
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const EmptyState(
              icon: Icons.cloud_off_rounded,
              title: 'Could not load trips',
              message: 'The database refused the request or could not be reached. '
                  'Check your connection, and that this account still has admin access.',
            ),
            OutlinedButton(
              onPressed: () => ref.invalidate(adminSnapshotProvider),
              child: const Text('Try again'),
            ),
            const SizedBox(height: 24),
          ]),
        ),
      );
    }
    if (_section == _Section.map) return const TrafficMapPage();

    final s = summary.value;
    if (s == null) return const Center(child: CircularProgressIndicator());
    if (s.totalTrips < 5) {
      return const Center(
        child: SingleChildScrollView(
          child: EmptyState(
            icon: Icons.filter_alt_off_outlined,
            title: 'Not enough trips to show',
            message: 'Fewer than 5 trips match these filters, so they stay hidden to protect privacy. '
                'Try a longer period.',
          ),
        ),
      );
    }
    return switch (_section) {
      _Section.overview => _Overview(summary: s),
      _Section.flows => _OdMatrix(summary: s),
      _Section.transit => _TourismTransit(summary: s),
      _ => _Recommendations(summary: s),
    };
  }
}

class _Rail extends StatelessWidget {
  const _Rail({required this.current, required this.onSelected});
  final _Section current;
  final ValueChanged<_Section> onSelected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final width = MediaQuery.textScalerOf(context).scale(84).clamp(84.0, 132.0);
    return ColoredBox(
      color: PortalColors.surface,
      child: SizedBox(
        width: width,
        child: ListView(padding: const EdgeInsets.symmetric(vertical: 8), children: [
          for (final s in _Section.values)
            Semantics(
              button: true,
              selected: s == current,
              child: InkWell(
                onTap: () => onSelected(s),
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 4),
                  decoration: BoxDecoration(
                    color: s == current ? PortalColors.hover : null,
                    border: Border(
                      left: BorderSide(width: 3, color: s == current ? PortalColors.accent : Colors.transparent),
                    ),
                  ),
                  child: Column(children: [
                    Icon(s.icon, size: 21, color: s == current ? PortalColors.accent : PortalColors.inkMuted),
                    const SizedBox(height: 4),
                    Text(
                      s.shortTitle,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontSize: 11.5,
                        color: s == current ? PortalColors.accent : PortalColors.inkMuted,
                        fontWeight: s == current ? FontWeight.w700 : FontWeight.w500,
                      ),
                    ),
                  ]),
                ),
              ),
            ),
        ]),
      ),
    );
  }
}

class _NavigationDrawer extends StatelessWidget {
  const _NavigationDrawer({required this.current, required this.onSelected});
  final _Section current;
  final ValueChanged<_Section> onSelected;

  @override
  Widget build(BuildContext context) => Drawer(
        backgroundColor: PortalColors.surface,
        shape: const RoundedRectangleBorder(),
        child: SafeArea(
          child: ListView(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
              child: Text('Government mobility portal', style: Theme.of(context).textTheme.titleMedium),
            ),
            for (final s in _Section.values)
              ListTile(
                leading: Icon(s.icon),
                title: Text(s.title),
                selected: s == current,
                selectedColor: PortalColors.accent,
                selectedTileColor: PortalColors.hover,
                onTap: () {
                  Navigator.of(context).pop();
                  onSelected(s);
                },
              ),
          ]),
        ),
      );
}

class _AccountMenu extends StatelessWidget {
  const _AccountMenu({required this.account, required this.demo, required this.onLeave});
  final String? account;
  final bool demo;
  final VoidCallback onLeave;

  @override
  Widget build(BuildContext context) => PopupMenuButton<void>(
        tooltip: 'Account',
        icon: const Icon(Icons.account_circle_outlined),
        itemBuilder: (_) => [
          if (account != null) PopupMenuItem(enabled: false, child: Text(account!)),
          PopupMenuItem(onTap: onLeave, child: Text(demo ? 'Leave sample data' : 'Sign out')),
        ],
      );
}

/// Always-visible answer to "is this live, and how much am I looking at?"
class _StatusBar extends ConsumerWidget {
  const _StatusBar();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final demo = ref.watch(adminDemoModeProvider);
    final online = ref.watch(portalConnectionProvider).value ?? false;
    final snapshot = ref.watch(adminSnapshotProvider).value;
    final shown = ref.watch(filteredTripsProvider).value?.length;

    final (label, colour) = demo
        ? ('Sample data, not real trips', const Color(0xFFC4562B))
        : online
            ? ('Live', const Color(0xFF2F7D4F))
            : ('Offline, reconnecting', const Color(0xFFB07A12));
    final notes = [
      if (shown != null) shown < 5 ? 'Under 5 trips match' : '${formatCount(shown)} trips match',
      if (!demo && snapshot != null) 'Updated ${DateFormat('h:mm:ss a').format(snapshot.receivedAt)}',
      if (snapshot?.truncated ?? false) 'Only the newest ${formatCount(snapshot!.trips.length)} trips are loaded',
      'Groups under 5 trips are hidden',
    ];

    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(
        color: PortalColors.surface,
        border: Border(top: BorderSide(color: PortalColors.line)),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Row(children: [
          Container(width: 8, height: 8, decoration: BoxDecoration(color: colour, shape: BoxShape.circle)),
          const SizedBox(width: 6),
          Text(label, style: theme.textTheme.bodySmall?.copyWith(color: PortalColors.ink, fontWeight: FontWeight.w600)),
          for (final n in notes) ...[
            const SizedBox(width: 16),
            Text(n, style: theme.textTheme.bodySmall),
          ],
        ]),
      ),
    );
  }
}

/// Page of figures, kept to a readable width on large monitors.
class _Page extends StatelessWidget {
  const _Page({required this.name, required this.children});
  final String name;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final side = box.maxWidth > 1180 ? (box.maxWidth - 1140) / 2 : 20.0;
        return ListView(
          key: PageStorageKey('portal-$name'),
          padding: EdgeInsets.fromLTRB(side, 20, side, 32),
          children: children,
        );
      });
}

class _Overview extends ConsumerWidget {
  const _Overview({required this.summary});
  final MobilitySummary summary;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final trips = ref.watch(filteredTripsProvider).value ?? const [];
    final delay = ref.watch(congestionModelProvider).delay(trips);
    final speed = CongestionModel.averageKmh(trips);

    return _Page(name: 'overview', children: [
      PortalPanel(
        child: PortalFigures(minWidth: 150, children: [
          PortalFigure(value: formatCount(summary.totalTrips), label: 'Trips analysed'),
          PortalFigure(value: '${(summary.publicTransportShare * 100).round()}%', label: 'Public transport share'),
          PortalFigure(value: speed == null ? '–' : '${speed.round()} km/h', label: 'Average road speed'),
          PortalFigure(
            value: delay == null ? '–' : '+${(delay * 100).round()}%',
            label: 'Extra travel time',
            colour: PortalColors.congestion(delay == null ? null : CongestionLevel.of(delay)),
          ),
          PortalFigure(
            value: summary.peakHours.isEmpty ? '–' : summary.peakHours.map(HourChart.label).join(', '),
            label: 'Peak hours',
          ),
          PortalFigure(value: formatCount(summary.suppressedCells), label: 'Groups hidden (under 5 trips)'),
        ]),
      ),
      const PortalHeading('Peak hour analytics', note: 'Trips by the hour they started, Indian time.'),
      PortalPanel(child: HourChart(hourly: summary.hourly, peaks: summary.peakHours, height: 160)),
      const PortalHeading('Mode share'),
      PortalPanel(
        child: Column(children: [
          for (final e in (summary.modeShare.entries.toList()..sort((a, b) => b.value.compareTo(a.value))))
            ShareRow(icon: e.key.icon, label: e.key.label, share: e.value),
        ]),
      ),
      const PortalHeading('Travel trend', note: 'Trips per day.'),
      PortalPanel(child: _TrendChart(days: summary.dailyTrips)),
    ]);
  }
}

class _TrendChart extends StatelessWidget {
  const _TrendChart({required this.days});
  final List<MapEntry<DateTime, int>> days;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (days.isEmpty) return Text('No day has 5 or more trips.', style: theme.textTheme.bodyMedium);
    final max = days.fold<int>(0, (a, e) => e.value > a ? e.value : a);
    final date = DateFormat('d MMM');
    return Column(children: [
      SizedBox(
        height: 120,
        child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          for (final e in days)
            Expanded(
              child: Tooltip(
                message: '${date.format(e.key)}: ${formatCount(e.value)} trips',
                child: SizedBox(
                  height: 120,
                  child: Align(
                    alignment: Alignment.bottomCenter,
                    child: Container(
                      constraints: const BoxConstraints(maxWidth: 40),
                      height: 1 + 119 * e.value / max,
                      margin: const EdgeInsets.symmetric(horizontal: 1),
                      decoration: const BoxDecoration(
                        color: PortalColors.bar,
                        borderRadius: BorderRadius.vertical(top: Radius.circular(2)),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ]),
      ),
      const Divider(),
      const SizedBox(height: 4),
      Row(children: [
        Expanded(child: Text(date.format(days.first.key), style: theme.textTheme.bodySmall)),
        if (days.length > 1) Text(date.format(days.last.key), style: theme.textTheme.bodySmall),
      ]),
    ]);
  }
}

class _OdMatrix extends StatelessWidget {
  const _OdMatrix({required this.summary});
  final MobilitySummary summary;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return _Page(name: 'flows', children: [
      Text('Busiest pairs of areas, each about 1 km wide. Pairs with fewer than 5 trips are hidden.',
          style: theme.textTheme.bodySmall),
      const SizedBox(height: 12),
      if (summary.topOd.isEmpty)
        PortalPanel(child: Text('No pair of areas has 5 or more trips.', style: theme.textTheme.bodyMedium))
      else
        PortalPanel(
          padding: EdgeInsets.zero,
          child: LayoutBuilder(
            builder: (context, box) => SingleChildScrollView(
              key: const PageStorageKey('table'),
              scrollDirection: Axis.horizontal,
              child: ConstrainedBox(
                constraints: BoxConstraints(minWidth: box.maxWidth),
                child: DataTable(
                  headingTextStyle: theme.textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w600),
                  dataTextStyle: theme.textTheme.bodyMedium,
                  dataRowMinHeight: 40,
                  dataRowMaxHeight: double.infinity,
                  columnSpacing: 24,
                  columns: const [
                    DataColumn(label: Text('Origin')),
                    DataColumn(label: Text('Destination')),
                    DataColumn(label: Text('Trips'), numeric: true),
                    DataColumn(label: Text('Main mode')),
                    DataColumn(label: Text('Average km'), numeric: true),
                  ],
                  rows: [
                    for (final p in summary.topOd)
                      DataRow(cells: [
                        DataCell(Text(TamilNadu.nameOf(p.origin))),
                        DataCell(Text(TamilNadu.nameOf(p.destination))),
                        DataCell(Text(formatCount(p.trips))),
                        DataCell(Row(mainAxisSize: MainAxisSize.min, children: [
                          Icon(p.dominantMode.icon, size: 18, color: PortalColors.inkMuted),
                          const SizedBox(width: 6),
                          Text(p.dominantMode.label),
                        ])),
                        DataCell(Text(p.avgKm.toStringAsFixed(1))),
                      ]),
                  ],
                ),
              ),
            ),
          ),
        ),
    ]);
  }
}

class _TourismTransit extends StatelessWidget {
  const _TourismTransit({required this.summary});
  final MobilitySummary summary;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    const transit = [TransportMode.bus, TransportMode.metro, TransportMode.train];
    return _Page(name: 'transit', children: [
      Text('Public transport share of all trips', style: theme.textTheme.titleMedium),
      const SizedBox(height: 8),
      PortalPanel(
        child: PortalFigures(minWidth: 96, children: [
          for (final m in transit)
            PortalFigure(
              value: summary.modeShare[m] == null ? '–' : '${(summary.modeShare[m]! * 100).round()}%',
              label: m.label,
            ),
        ]),
      ),
      const PortalHeading('Tourist flow', note: 'Weekend journeys of 30 km or more, by where they ended.'),
      PortalPanel(
        child: summary.tourismByDestination.isEmpty
            ? Text('No destination has 5 or more long weekend trips.', style: theme.textTheme.bodyMedium)
            : Column(children: [
                for (final c in summary.tourismByDestination)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Row(children: [
                      const Icon(Icons.landscape_outlined, size: 18, color: PortalColors.inkMuted),
                      const SizedBox(width: 10),
                      Expanded(child: Text(TamilNadu.nameOf(c.zone), style: theme.textTheme.bodyMedium)),
                      const SizedBox(width: 8),
                      Text('${formatCount(c.weight)} trips', style: theme.textTheme.labelLarge),
                    ]),
                  ),
              ]),
      ),
    ]);
  }
}

class _Recommendations extends StatelessWidget {
  const _Recommendations({required this.summary});
  final MobilitySummary summary;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (summary.recommendations.isEmpty) {
      return const Center(
        child: SingleChildScrollView(
          child: EmptyState(
            icon: Icons.check_circle_outline,
            title: 'No recommendations yet',
            message: 'More trips are needed to make a reliable suggestion.',
          ),
        ),
      );
    }
    return _Page(name: 'actions', children: [
      Text('Worked out from the trips that match the filters. Treat them as places to look first, not decisions.',
          style: theme.textTheme.bodySmall),
      const SizedBox(height: 12),
      for (final r in summary.recommendations) ...[
        PortalPanel(
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(_icon(r.kind), size: 20, color: PortalColors.inkMuted),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(r.title, style: theme.textTheme.titleMedium),
                const SizedBox(height: 3),
                Text(r.rationale, style: theme.textTheme.bodySmall),
              ]),
            ),
            const SizedBox(width: 12),
            Pill(
              switch (r.priority) {
                Priority.high => 'High',
                Priority.medium => 'Medium',
                Priority.low => 'Low',
              },
              color: r.priority == Priority.high ? const Color(0xFF9B1C1C) : PortalColors.inkMuted,
              background: r.priority == Priority.high ? const Color(0xFFF7E1DC) : PortalColors.hover,
            ),
          ]),
        ),
        const SizedBox(height: 8),
      ],
    ]);
  }

  IconData _icon(RecommendationKind k) => switch (k) {
        RecommendationKind.busFrequency => Icons.directions_bus_outlined,
        RecommendationKind.newBusStop => Icons.add_location_alt_outlined,
        RecommendationKind.roadExpansion => Icons.add_road_rounded,
        RecommendationKind.tourismFacility => Icons.landscape_outlined,
        RecommendationKind.parking => Icons.local_parking_rounded,
      };
}
