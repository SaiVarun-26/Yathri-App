import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/widgets/common_widgets.dart';
import '../../trips/domain/transport_mode.dart';
import '../../trips/presentation/mode_visuals.dart';
import '../domain/data_source.dart';
import '../domain/mobility_analytics.dart';
import '../domain/officer.dart';
import '../domain/region.dart';
import '../providers/admin_providers.dart';
import 'advisories_page.dart';
import 'analytics_page.dart';
import 'home_page.dart';
import 'portal_theme.dart';
import 'traffic_map_page.dart';
import 'widgets/data_source_controls.dart';
import 'widgets/filter_bar.dart';
import 'widgets/no_trips_yet.dart';
import 'widgets/officer_bar.dart';
import 'widgets/portal_widgets.dart';

enum _Section {
  home('Today', 'Home', Icons.dashboard_outlined, Permission.dashboardRead),
  map('Map', 'Map', Icons.map_outlined, Permission.heatmapRead),
  analytics('Analytics', 'Analytics', Icons.insert_chart_outlined_rounded, Permission.analyticsRead),
  flows('Origin–Destination', 'Flows', Icons.compare_arrows_rounded, Permission.analyticsRead),
  transit('Tourism & Transit', 'Transit', Icons.directions_bus_outlined, Permission.analyticsRead),
  actions('Recommendations', 'Actions', Icons.checklist_rounded, Permission.analyticsRead),
  advisories('Public advisories', 'Advisories', Icons.campaign_outlined, Permission.dashboardRead);

  const _Section(this.title, this.shortTitle, this.icon, this.needs);
  final String title;
  final String shortTitle;
  final IconData icon;

  /// Without this, the officer does not see the page at all.
  final Permission needs;

  /// The map is named after the region.
  String titleFor(Region region) => this == map ? '${region.name} map' : title;

  /// Home is always today, and advisories are written rather than analysed, so
  /// the traffic filters don't apply to them.
  bool get filtered => this != home && this != advisories;
}

/// Government mobility portal. Shipped as a separate entry point
/// (`lib/admin_main.dart`) so none of this code is in the citizen app.
class AdminDashboard extends ConsumerStatefulWidget {
  const AdminDashboard({super.key, required this.onSignOut});
  final VoidCallback onSignOut;

  @override
  ConsumerState<AdminDashboard> createState() => _AdminDashboardState();
}

class _AdminDashboardState extends ConsumerState<AdminDashboard> {
  _Section _chosen = _Section.home;

  /// Home, if the page that was open is no longer permitted.
  _Section get _section => ref.read(officerProvider).can(_chosen.needs) ? _chosen : _Section.home;

  void _open(_Section s) => setState(() => _chosen = s);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final officer = ref.watch(officerProvider);
    final sections = [for (final s in _Section.values) if (officer.can(s.needs)) s];
    final size = MediaQuery.sizeOf(context);
    final rail = size.width >= 720;
    // The switch gets a row of its own where the title would be squeezed.
    final wide = size.width >= MediaQuery.textScalerOf(context).scale(860);
    // The full name, where the page's title still fits beside it.
    final named = size.width >= MediaQuery.textScalerOf(context).scale(wide ? 1000 : 600);
    final body = _section == _Section.advisories ? const AdvisoriesPage() : _analytics();

    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 52,
        title: Text.rich(
          TextSpan(children: [
            TextSpan(
              text: named ? 'FlowAtlas Government Portal' : 'FlowAtlas',
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            TextSpan(
              text: '  ${_section.titleFor(ref.watch(regionProvider))}',
              style: TextStyle(color: PortalColors.inkMuted, fontWeight: FontWeight.w500),
            ),
          ]),
          style: theme.textTheme.titleLarge,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          if (wide) ...const [DataSourceChip(), SizedBox(width: 12), DataSourceSwitch(), SizedBox(width: 8)],
          AccountMenu(onSignOut: widget.onSignOut),
          const SizedBox(width: 8),
        ],
      ),
      drawer: rail ? null : _NavigationDrawer(sections: sections, current: _section, onSelected: _open),
      body: SafeArea(
        child: Column(children: [
          // The account menu has the same details where there is no room.
          if (size.height >= MediaQuery.textScalerOf(context).scale(600)) const OfficerBar(),
          Expanded(
            child: Row(children: [
              if (rail) ...[
                _Rail(sections: sections, current: _section, onSelected: _open),
                const VerticalDivider(width: 1),
              ],
              Expanded(
                child: Column(children: [
                  if (!wide) const _SourceRow(),
                  if (_section.filtered) const TrafficFilterBar(),
                  Expanded(child: body),
                  const _StatusBar(),
                ]),
              ),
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
                  'Check your connection, and that this account still has access to this region.',
            ),
            OutlinedButton(
              onPressed: () => reloadTrips(ref),
              child: const Text('Try again'),
            ),
            const SizedBox(height: 24),
          ]),
        ),
      );
    }
    if (!summary.hasValue && ref.watch(liveStatusProvider) == LiveStatus.offline) {
      return const Center(
        child: SingleChildScrollView(
          child: EmptyState(
            icon: Icons.cloud_off_rounded,
            title: 'Firebase cannot be reached',
            message: 'Check your connection. Trips appear here by themselves once it is back.',
          ),
        ),
      );
    }
    switch (ref.watch(noTripsYetProvider)) {
      case null:
        return const Center(child: CircularProgressIndicator());
      case true:
        return const NoTripsYet();
      case false:
    }
    if (_section == _Section.home) {
      return PortalHomePage(
        onOpenArea: !ref.watch(officerProvider).can(_Section.map.needs)
            ? null
            : (area) {
                // The list counts today, so the map opens on today as well.
                ref.read(trafficFilterProvider.notifier).showToday();
                ref.read(selectedAreaProvider.notifier).select(area);
                _open(_Section.map);
              },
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
      _Section.analytics => AnalyticsPage(summary: s),
      _Section.flows => _OdMatrix(summary: s),
      _Section.transit => _TourismTransit(summary: s),
      _ => _Recommendations(summary: s),
    };
  }
}

class _Rail extends StatelessWidget {
  const _Rail({required this.sections, required this.current, required this.onSelected});
  final List<_Section> sections;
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
          for (final s in sections)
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

class _NavigationDrawer extends ConsumerWidget {
  const _NavigationDrawer({required this.sections, required this.current, required this.onSelected});
  final List<_Section> sections;
  final _Section current;
  final ValueChanged<_Section> onSelected;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Drawer(
        backgroundColor: PortalColors.surface,
        shape: const RoundedRectangleBorder(),
        child: SafeArea(
          child: ListView(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
              child: Text(ref.watch(officerProvider).government, style: Theme.of(context).textTheme.titleMedium),
            ),
            for (final s in sections)
              ListTile(
                leading: Icon(s.icon),
                title: Text(s.titleFor(ref.watch(regionProvider))),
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

/// The data source controls on screens too narrow for them in the title bar.
class _SourceRow extends StatelessWidget {
  const _SourceRow();

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        decoration: const BoxDecoration(
          color: PortalColors.surface,
          border: Border(bottom: BorderSide(color: PortalColors.line)),
        ),
        child: const SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(children: [DataSourceSwitch(), SizedBox(width: 12), DataSourceChip()]),
        ),
      );
}

/// Always-visible answer to "is this live, and how much am I looking at?"
class _StatusBar extends ConsumerWidget {
  const _StatusBar();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final status = ref.watch(liveStatusProvider);
    final snapshot = ref.watch(adminSnapshotProvider).value;
    final shown = ref.watch(filteredTripsProvider).value?.length;

    final (label, colour) = switch (status) {
      null => ('Sample data, not real trips', const Color(0xFFC4562B)),
      LiveStatus.connected || LiveStatus.waiting => ('Live', PortalColors.live(LiveStatus.connected)),
      LiveStatus.offline => ('Offline, reconnecting', PortalColors.live(status)),
      LiveStatus.connecting || LiveStatus.refused => (status.label, PortalColors.live(status)),
    };
    final notes = [
      if (shown != null) shown < 5 ? 'Under 5 trips match' : '${formatCount(context, shown)} trips match',
      if (status != null && snapshot != null) 'Updated ${DateFormat('h:mm:ss a').format(snapshot.receivedAt)}',
      if (snapshot?.truncated ?? false) 'Only the newest ${formatCount(context, snapshot!.trips.length)} trips are loaded',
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
          StatusDot(colour),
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

class _OdMatrix extends ConsumerWidget {
  const _OdMatrix({required this.summary});
  final MobilitySummary summary;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final region = ref.watch(regionProvider);
    return PortalPage(name: 'flows', children: [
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
                    DataColumn(label: Text('Average distance'), numeric: true),
                  ],
                  rows: [
                    for (final p in summary.topOd)
                      DataRow(cells: [
                        DataCell(Text(region.nameOf(p.origin))),
                        DataCell(Text(region.nameOf(p.destination))),
                        DataCell(Text(formatCount(context, p.trips))),
                        DataCell(Row(mainAxisSize: MainAxisSize.min, children: [
                          Icon(p.dominantMode.icon, size: 18, color: PortalColors.inkMuted),
                          const SizedBox(width: 6),
                          Text(p.dominantMode.label),
                        ])),
                        DataCell(Text(region.config.distance(p.avgKm, exact: true))),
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

class _TourismTransit extends ConsumerWidget {
  const _TourismTransit({required this.summary});
  final MobilitySummary summary;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final region = ref.watch(regionProvider);
    const transit = [TransportMode.bus, TransportMode.metro, TransportMode.train];
    return PortalPage(name: 'transit', children: [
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
      PortalHeading(
        'Tourist flow',
        note: 'Weekend journeys of ${region.config.distance(MobilityAnalytics.tourismKm)} or more, by where they ended.',
      ),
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
                      Expanded(child: Text(region.nameOf(c.zone), style: theme.textTheme.bodyMedium)),
                      const SizedBox(width: 8),
                      Text('${formatCount(context, c.weight)} trips', style: theme.textTheme.labelLarge),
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
    return PortalPage(name: 'actions', children: [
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
