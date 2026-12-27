import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../trips/domain/transport_mode.dart';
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
import 'widgets/portal_charts.dart';
import 'widgets/portal_table.dart';
import 'widgets/portal_widgets.dart';

enum _Section {
  home('Today', 'Home', Icons.home_outlined, Permission.dashboardRead),
  map('Map', 'Map', Icons.map_outlined, Permission.heatmapRead),
  analytics('Analytics', 'Analytics', Icons.insert_chart_outlined, Permission.analyticsRead),
  flows('Origin–Destination', 'Flows', Icons.compare_arrows, Permission.analyticsRead),
  transit('Tourism & Transit', 'Transit', Icons.directions_bus_outlined, Permission.analyticsRead),
  actions('Recommendations', 'Actions', Icons.checklist, Permission.analyticsRead),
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
    final officer = ref.watch(officerProvider);
    final sections = [for (final s in _Section.values) if (officer.can(s.needs)) s];
    final size = MediaQuery.sizeOf(context);
    final scaler = MediaQuery.textScalerOf(context);
    final rail = size.width >= 720;
    // The switch gets a row of its own where the title would be squeezed.
    final wide = size.width >= scaler.scale(860);
    // The account menu has the same details where there is no room.
    final profile = size.height >= scaler.scale(600);
    // The state of the data joins the officer's profile if one line fits both.
    final oneLine = profile && size.width >= scaler.scale(1400);
    final section = _section;
    // The filters lie over the map where there is room for them.
    final overMap = section == _Section.map && wide && size.height >= 600;
    final page = section == _Section.advisories ? const AdvisoriesPage() : _analytics(overMap);

    return Scaffold(
      appBar: _TitleBar(
        title: section.titleFor(ref.watch(regionProvider)),
        // The full name, where the page's title still fits beside it.
        named: size.width >= scaler.scale(wide ? 1000 : 600),
        menu: !rail,
        source: wide,
        onSignOut: widget.onSignOut,
      ),
      drawer: rail ? null : _NavigationDrawer(sections: sections, current: section, onSelected: _open),
      body: SafeArea(
        child: Column(children: [
          if (profile) OfficerBar(status: oneLine ? const _DataNotes() : null),
          Expanded(
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              if (rail) _Rail(sections: sections, current: section, onSelected: _open),
              Expanded(
                child: Column(children: [
                  if (!wide) const _SourceRow(),
                  if (section.filtered && !overMap) const TrafficFilterBar(),
                  Expanded(
                    child: Reveal(
                      key: ValueKey(section),
                      blur: section != _Section.map && section != _Section.home,
                      child: page,
                    ),
                  ),
                  if (!oneLine) const _StatusBar(),
                ]),
              ),
            ]),
          ),
        ]),
      ),
    );
  }

  Widget _analytics(bool filtersOverMap) {
    // The map takes each new hour by itself. The page need not start over.
    final (hasError, hasValue) = ref.watch(filteredTripsProvider.select((t) => (t.hasError, t.hasValue)));
    if (hasError && !hasValue) {
      return PortalNotice(
        title: 'Could not load trips',
        message: 'The database refused the request or could not be reached. '
            'Check your connection, and that this account still has access to this region.',
        action: OutlinedButton(onPressed: () => reloadTrips(ref), child: const Text('Try again')),
      );
    }
    if (!hasValue && ref.watch(liveStatusProvider) == LiveStatus.offline) {
      return const PortalNotice(
        title: 'Firebase cannot be reached',
        message: 'Check your connection. Trips appear here by themselves once it is back.',
      );
    }
    switch (ref.watch(noTripsYetProvider)) {
      case null:
        return const Center(child: PortalLoader());
      case true:
        return const NoTripsYet();
      case false:
    }
    if (_section == _Section.home) {
      return PortalHomePage(
        onOpenArea: !ref.watch(officerProvider).can(_Section.map.needs)
            ? null
            : (area) {
                // Home counts today, so the map opens on today as well.
                ref.read(trafficFilterProvider.notifier).showToday();
                ref.read(selectedAreaProvider.notifier).select(area);
                _open(_Section.map);
              },
      );
    }
    if (_section == _Section.map) return TrafficMapPage(filters: filtersOverMap);

    final s = ref.watch(mobilitySummaryProvider).value;
    if (s == null) return const Center(child: PortalLoader());
    if (s.totalTrips < 5) {
      return const PortalNotice(
        title: 'Not enough trips to show',
        message: 'Fewer than 5 trips match these filters, so they stay hidden to protect privacy. '
            'Try a longer period.',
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

/// The product, the page, where its data comes from and the account.
class _TitleBar extends StatelessWidget implements PreferredSizeWidget {
  const _TitleBar({
    required this.title,
    required this.named,
    required this.menu,
    required this.source,
    required this.onSignOut,
  });
  final String title;
  final bool named;
  final bool menu;
  final bool source;
  final VoidCallback onSignOut;

  @override
  Size get preferredSize => const Size.fromHeight(48);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: PortalColors.surface,
        border: Border(bottom: BorderSide(color: PortalColors.line)),
      ),
      child: SafeArea(
        bottom: false,
        child: SizedBox(
          height: 48,
          child: Material(
            type: MaterialType.transparency,
            child: Row(children: [
              if (menu)
                IconButton(
                  tooltip: 'Pages',
                  onPressed: () => Scaffold.of(context).openDrawer(),
                  icon: const Icon(Icons.menu_rounded, size: 20, color: PortalColors.ink),
                )
              else
                const SizedBox(width: Gap.x2),
              Expanded(
                child: Text.rich(
                  TextSpan(children: [
                    TextSpan(text: named ? 'FlowAtlas Government Portal' : 'FlowAtlas'),
                    TextSpan(
                      text: '   $title',
                      style: const TextStyle(color: PortalColors.inkMuted, fontWeight: FontWeight.w400),
                    ),
                  ]),
                  style: theme.textTheme.titleLarge?.copyWith(fontSize: 14),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (source) ...const [DataSourceChip(), SizedBox(width: Gap.x2), DataSourceSwitch()],
              AccountMenu(onSignOut: onSignOut),
              const SizedBox(width: Gap.x1),
            ]),
          ),
        ),
      ),
    );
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
    final width = MediaQuery.textScalerOf(context).scale(72).clamp(72.0, 128.0);
    return Container(
      width: width,
      decoration: const BoxDecoration(
        color: PortalColors.surface,
        border: Border(right: BorderSide(color: PortalColors.line)),
      ),
      child: ListView(padding: const EdgeInsets.symmetric(vertical: Gap.x1), children: [
        for (final s in sections)
          Semantics(
            button: true,
            selected: s == current,
            child: Material(
              type: MaterialType.transparency,
              child: InkWell(
                onTap: () => onSelected(s),
                child: AnimatedContainer(
                  duration: Motion.of(context, Motion.hover),
                  curve: Motion.curve,
                  constraints: const BoxConstraints(minHeight: 56),
                  padding: const EdgeInsets.symmetric(vertical: Gap.x1, horizontal: Gap.half),
                  decoration: BoxDecoration(
                    border: Border(
                      left: BorderSide(
                        width: 2,
                        color: PortalColors.accent.withValues(alpha: s == current ? 1 : 0),
                      ),
                    ),
                  ),
                  child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                    Icon(s.icon, size: 20, color: s == current ? PortalColors.accent : PortalColors.inkMuted),
                    const SizedBox(height: Gap.half),
                    Text(
                      s.shortTitle,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.labelSmall?.copyWith(
                        letterSpacing: 0,
                        color: s == current ? PortalColors.ink : PortalColors.inkMuted,
                      ),
                    ),
                  ]),
                ),
              ),
            ),
          ),
      ]),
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
              padding: const EdgeInsets.all(Gap.x2),
              child: Text(ref.watch(officerProvider).government, style: Theme.of(context).textTheme.titleMedium),
            ),
            for (final s in sections)
              ListTile(
                leading: Icon(s.icon, size: 20),
                title: Text(s.titleFor(ref.watch(regionProvider))),
                selected: s == current,
                selectedColor: PortalColors.accent,
                selectedTileColor: PortalColors.canvas,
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
          padding: EdgeInsets.symmetric(horizontal: Gap.x2, vertical: Gap.x1),
          child: Row(children: [DataSourceSwitch(), SizedBox(width: Gap.x2), DataSourceChip()]),
        ),
      );
}

/// How much is on show, how fresh it is and what is left out.
class _DataNotes extends ConsumerWidget {
  const _DataNotes();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(liveStatusProvider);
    final snapshot = ref.watch(adminSnapshotProvider).value;
    final shown = ref.watch(filteredTripsProvider).value?.length;
    final notes = [
      if (shown != null) shown < 5 ? 'Under 5 trips match' : '${formatCount(context, shown)} trips match',
      if (status != null && snapshot != null) 'Updated ${DateFormat('h:mm:ss a').format(snapshot.receivedAt)}',
      if (snapshot?.truncated ?? false) 'Only the newest ${formatCount(context, snapshot!.trips.length)} trips are loaded',
      'Groups under 5 are hidden',
    ];
    return Row(mainAxisSize: MainAxisSize.min, children: [
      for (final (i, n) in notes.indexed) ...[
        if (i > 0) const SizedBox(width: Gap.x2),
        Text(n, style: Theme.of(context).textTheme.bodySmall),
      ],
    ]);
  }
}

/// [_DataNotes] along the bottom, where they do not fit beside the profile.
class _StatusBar extends StatelessWidget {
  const _StatusBar();

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        decoration: const BoxDecoration(
          color: PortalColors.surface,
          border: Border(top: BorderSide(color: PortalColors.line)),
        ),
        child: const SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: EdgeInsets.symmetric(horizontal: Gap.x2, vertical: Gap.half),
          child: _DataNotes(),
        ),
      );
}

class _OdMatrix extends ConsumerWidget {
  const _OdMatrix({required this.summary});
  final MobilitySummary summary;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final region = ref.watch(regionProvider);
    return PortalPage(name: 'flows', children: [
      PortalPanel(
        title: 'Busiest pairs of areas',
        note: 'Each area is about 1 km wide. Pairs with fewer than 5 trips are hidden.',
        padding: EdgeInsets.fromLTRB(0, Gap.x2, 0, summary.topOd.isEmpty ? Gap.x2 : Gap.x1),
        child: summary.topOd.isEmpty
            ? Padding(
                padding: const EdgeInsets.symmetric(horizontal: Gap.x2),
                child: Text('No pair of areas has 5 or more trips.', style: Theme.of(context).textTheme.bodyMedium),
              )
            : PortalTable(
                name: 'flows',
                sortBy: 2,
                search: 'Find a place',
                columns: const [
                  PortalColumn('Origin', numeric: false, width: 176),
                  PortalColumn('Destination', numeric: false, width: 176),
                  PortalColumn('Trips'),
                  PortalColumn('Main mode', numeric: false, width: 112),
                  PortalColumn('Average distance'),
                ],
                rows: [
                  for (final p in summary.topOd)
                    PortalTableRow(
                      cells: [
                        region.nameOf(p.origin),
                        region.nameOf(p.destination),
                        formatCount(context, p.trips),
                        p.dominantMode.label,
                        region.config.distance(p.avgKm, exact: true),
                      ],
                      values: [
                        region.nameOf(p.origin),
                        region.nameOf(p.destination),
                        p.trips,
                        p.dominantMode.label,
                        p.avgKm,
                      ],
                    ),
                ],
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
    final region = ref.watch(regionProvider);
    const transit = [TransportMode.bus, TransportMode.metro, TransportMode.train];
    final places = summary.tourismByDestination;
    return PortalPage(name: 'transit', children: [
      PortalRow(children: [
        (
          1,
          PortalPanel(
            title: 'Public transport',
            note: 'Share of all trips.',
            child: Column(children: [
              for (final m in transit)
                BarRow(
                  label: m.label,
                  share: summary.modeShare[m] ?? 0,
                  value: summary.modeShare[m] == null ? '–' : '${(summary.modeShare[m]! * 100).round()}%',
                ),
            ]),
          ),
        ),
        (
          2,
          PortalPanel(
            title: 'Tourist flow',
            note: 'Weekend journeys of ${region.config.distance(MobilityAnalytics.tourismKm)} or more, by where they ended.',
            child: places.isEmpty
                ? Text('No destination has 5 or more long weekend trips.', style: Theme.of(context).textTheme.bodyMedium)
                : Column(children: [
                    for (final c in places)
                      BarRow(
                        label: region.nameOf(c.zone),
                        share: c.weight / places.first.weight,
                        value: '${formatCount(context, c.weight)} trips',
                      ),
                  ]),
          ),
        ),
      ]),
    ]);
  }
}

class _Recommendations extends StatelessWidget {
  const _Recommendations({required this.summary});
  final MobilitySummary summary;

  @override
  Widget build(BuildContext context) {
    if (summary.recommendations.isEmpty) {
      return const PortalNotice(
        title: 'No recommendations yet',
        message: 'More trips are needed to make a reliable suggestion.',
      );
    }
    return PortalPage(name: 'actions', children: [
      PortalPanel(
        title: 'Places to look first',
        note: 'Worked out from the trips that match the filters. Treat them as a starting point, not as decisions.',
        padding: const EdgeInsets.only(top: Gap.x1),
        child: Column(children: [for (final r in summary.recommendations) _RecommendationRow(r)]),
      ),
    ]);
  }
}

/// Priority, what to do and why, in one line where there is room.
class _RecommendationRow extends StatelessWidget {
  const _RecommendationRow(this.item);
  final Recommendation item;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final (priority, colour) = switch (item.priority) {
      Priority.high => ('High', PortalColors.red),
      Priority.medium => ('Medium', PortalColors.orange),
      Priority.low => ('Low', PortalColors.mark),
    };
    final kind = switch (item.kind) {
      RecommendationKind.busFrequency => 'Bus frequency',
      RecommendationKind.newBusStop => 'New bus stop',
      RecommendationKind.roadExpansion => 'Road',
      RecommendationKind.tourismFacility => 'Tourism',
      RecommendationKind.parking => 'Parking',
    };
    final title = Text(item.title, style: theme.textTheme.titleMedium?.copyWith(height: 20 / 13));
    final reason = Text(item.rationale, style: theme.textTheme.bodyMedium?.copyWith(color: PortalColors.inkMuted));
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: Gap.x2, vertical: 12),
      decoration: const BoxDecoration(border: Border(top: BorderSide(color: PortalColors.line))),
      child: LayoutBuilder(builder: (context, box) {
        final scaler = MediaQuery.textScalerOf(context);
        final tag = Row(mainAxisSize: MainAxisSize.min, children: [
          StatusDot(colour),
          const SizedBox(width: Gap.x1),
          Text(priority, style: theme.textTheme.labelMedium),
        ]);
        if (box.maxWidth < scaler.scale(840)) {
          return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Wrap(spacing: Gap.x2, children: [tag, Text(kind, style: theme.textTheme.bodySmall)]),
            const SizedBox(height: Gap.half),
            title,
            reason,
          ]);
        }
        return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(width: scaler.scale(88), child: Padding(padding: const EdgeInsets.only(top: 2), child: tag)),
          SizedBox(
            width: scaler.scale(112),
            child: Padding(padding: const EdgeInsets.only(top: 2), child: Text(kind, style: theme.textTheme.bodySmall)),
          ),
          Expanded(flex: 2, child: title),
          const SizedBox(width: Gap.x3),
          Expanded(flex: 3, child: reason),
        ]);
      }),
    );
  }
}
