import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';

import '../../../../core/geo/base_map.dart';
import '../../../trips/domain/zone.dart';
import '../../domain/area_traffic.dart';
import '../../domain/mobility_analytics.dart';
import '../../domain/region.dart';
import '../../domain/region_config.dart';
import '../../providers/admin_providers.dart';
import '../portal_theme.dart';
import 'area_hover_card.dart';
import 'area_paths.dart';
import 'heat_layer.dart';
import 'portal_widgets.dart';

/// What the colours on the map stand for.
enum MapMeasure {
  density('Density', 'trip density'),
  trips('Trips', 'trips'),
  congestion('Congestion', 'congestion');

  const MapMeasure(this.label, this.meaning);
  final String label;
  final String meaning;
}

/// What a [RegionMap] shows. The page chooses it, the map only draws it.
@immutable
class MapContent {
  const MapContent({
    required this.open,
    required this.level,
    required this.areas,
    required this.cells,
    required this.cellKm,
    required this.mostTrips,
    required this.mostInCell,
    required this.loading,
  });

  /// The area that fills the view, or null for the whole region.
  final Area? open;

  /// Of [areas].
  final AreaLevel level;

  /// The areas to tell apart, busiest first. Empty at the closest view.
  final List<AreaTraffic> areas;
  final List<HeatCell> cells;

  /// How wide each of [cells] is.
  final int cellKm;

  /// Trips the strongest colour stands for, by area and by cell.
  final int mostTrips;
  final int mostInCell;
  final bool loading;
}

/// The region with its boundaries, its trips as a density surface or by area,
/// and whatever the page lays over it.
class RegionMap extends ConsumerStatefulWidget {
  const RegionMap({
    super.key,
    required this.content,
    required this.onOpen,
    this.toolbar,
    this.footer,
    this.besidePanel = false,
  });
  final MapContent content;

  /// Called with the area that was selected, or null for the whole region.
  final ValueChanged<Area?> onOpen;

  /// Along the top.
  final Widget? toolbar;

  /// Along the bottom.
  final Widget? footer;

  /// Whether there is a panel next to it that can be hidden for more map.
  final bool besidePanel;

  @override
  ConsumerState<RegionMap> createState() => _RegionMapState();
}

class _RegionMapState extends ConsumerState<RegionMap> with SingleTickerProviderStateMixin {
  late final Region _region = ref.read(regionProvider);
  late final LatLngBounds _regionBounds = _boxOf(_region.config.bounds);

  late final _paths = AreaPaths(_region);
  late final _tiles = BaseMap.mutedTiles(packageName: 'in.yathri.admin');

  /// The names of the areas on show, placed busiest first. Kept while the
  /// filters change, so names do not come and go as the hours play.
  _AreaNames _names = const _AreaNames(areas: []);
  bool _namedByTrips = false;

  final _map = MapController();
  late final AnimationController _flight =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 800))..addListener(_onFlight);

  late LatLng _from = _regionBounds.center;
  late LatLng _to = _from;
  late double _fromZoom = _region.config.defaultZoom;
  late double _toZoom = _fromZoom;

  bool _ready = false;
  Size? _size;
  HeatCell? _hoverCell;
  MapMeasure _measure = MapMeasure.density;

  @override
  void didUpdateWidget(RegionMap old) {
    super.didUpdateWidget(old);
    if (old.content.open != widget.content.open) {
      _hoverCell = null;
      _frame(widget.content.open);
    }
  }

  @override
  void dispose() {
    _flight.dispose();
    _map.dispose();
    super.dispose();
  }

  void _onFlight() {
    final t = Curves.easeInOutCubic.transform(_flight.value);
    _map.move(
      LatLng(
        lerpDouble(_from.latitude, _to.latitude, t)!,
        lerpDouble(_from.longitude, _to.longitude, t)!,
      ),
      lerpDouble(_fromZoom, _toZoom, t)!,
    );
  }

  static LatLngBounds _boxOf(GeoBox b, {double margin = 0}) => LatLngBounds(
        LatLng(math.max(-85, b.south - margin), b.west - margin),
        LatLng(math.min(85, b.north + margin), b.east + margin),
      );

  CameraFit _fit(Area? area) => CameraFit.bounds(
        bounds: area == null ? _regionBounds : _boxOf(area.bounds),
        // Clear of what lies along the top and bottom.
        padding: EdgeInsets.fromLTRB(
          Gap.x3,
          widget.toolbar == null ? Gap.x3 : 64,
          Gap.x3,
          widget.footer == null ? Gap.x3 : 96,
        ),
        maxZoom: 13,
      );

  double get _minZoom => _region.config.defaultZoom - 1;

  /// Moves the camera so [area], or the whole region, fills the view.
  void _frame(Area? area, {bool animate = true}) {
    if (!_ready) return;
    final target = _fit(area).fit(_map.camera);
    _fly(target.center, target.zoom, animate: animate);
  }

  void _zoomBy(double delta) =>
      _fly(_map.camera.center, (_map.camera.zoom + delta).clamp(_minZoom, 14.0), animate: true);

  void _fly(LatLng center, double zoom, {required bool animate}) {
    if (!animate || MediaQuery.disableAnimationsOf(context)) {
      _flight.stop();
      _map.move(center, zoom);
      return;
    }
    _from = _map.camera.center;
    _fromZoom = _map.camera.zoom;
    _to = center;
    _toZoom = zoom;
    _flight.forward(from: 0);
  }

  /// The area a point on the map stands for: one of those on show, or a
  /// neighbour of the open one when the point is outside it.
  Area? _areaAt(LatLng point) {
    final MapContent(:open, :areas) = widget.content;
    final smallest = _region.at(point.latitude, point.longitude);
    if (smallest == null) return null;
    if (open != null && !smallest.isWithin(open)) return smallest.atLevel(open.level);
    return areas.isEmpty ? open : smallest.atLevel(areas.first.area.level);
  }

  void _hover(LatLng point) {
    if (widget.content.areas.isNotEmpty) {
      final area = _areaAt(point);
      if (area != ref.read(hoveredAreaProvider)) ref.read(hoveredAreaProvider.notifier).set(area);
      return;
    }
    final zone = Zone.fromLatLng(point.latitude, point.longitude);
    HeatCell? hit;
    for (final c in widget.content.cells) {
      if (c.zone == zone) {
        hit = c;
        break;
      }
    }
    if (hit?.zone != _hoverCell?.zone) setState(() => _hoverCell = hit);
  }

  void _tap(LatLng point) {
    final area = _areaAt(point);
    if (area == null || area == widget.content.open) return _hover(point);
    ref.read(hoveredAreaProvider.notifier).set(null);
    widget.onOpen(area);
  }

  void _leave() {
    ref.read(hoveredAreaProvider.notifier).set(null);
    if (_hoverCell != null) setState(() => _hoverCell = null);
  }

  void _nameAreas(List<AreaTraffic> areas) {
    if (_namedByTrips && _names.areas.length == areas.length && _names.areas.contains(areas.first.area)) return;
    _names = _AreaNames(areas: [for (final t in areas) t.area]);
    _namedByTrips = areas.first.hasData;
  }

  Color _fill(AreaTraffic t) {
    if (_measure == MapMeasure.density || !t.hasData) return PortalColors.surface.withValues(alpha: 0);
    if (_measure == MapMeasure.congestion) {
      return PortalColors.congestion(t.level).withValues(alpha: t.level == null ? 0.08 : 0.42);
    }
    return PortalColors.quantity(math.sqrt(t.trips / math.max(1, widget.content.mostTrips))).withValues(alpha: 0.72);
  }

  @override
  Widget build(BuildContext context) {
    final MapContent(:open, :areas, :cells) = widget.content;
    // The smallest areas have nothing inside them but the density.
    final closest = areas.isEmpty;
    final density = closest || _measure == MapMeasure.density;
    final hovered = ref.watch(hoveredAreaProvider);
    final empty = density ? cells.isEmpty : !areas.any((a) => a.hasData);
    if (!closest) _nameAreas(areas);

    return LayoutBuilder(builder: (context, box) {
      if (_size != null && _size != box.biggest) {
        // Rotated, folded or resized: frame the same place again.
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _frame(widget.content.open, animate: false);
        });
      }
      _size = box.biggest;
      final compact = box.maxWidth < 560;

      return ClipRect(
        child: Stack(children: [
          Semantics(
            label: closest
                ? 'Heatmap of trips in ${open!.name}. The same figures are in the list beside it.'
                : 'Map of ${open?.name ?? _region.name} by ${density ? 'trip density' : widget.content.level.one}. '
                    'The same figures are in the list beside it.',
            child: MouseRegion(
              cursor: !closest && hovered != null ? SystemMouseCursors.click : MouseCursor.defer,
              onExit: (_) => _leave(),
              child: FlutterMap(
                mapController: _map,
                options: MapOptions(
                  // Must lie inside cameraConstraint, which is checked before the fit.
                  initialCenter: (open == null ? _regionBounds : _boxOf(open.bounds)).center,
                  initialZoom: _region.config.defaultZoom,
                  initialCameraFit: _fit(open),
                  minZoom: _minZoom,
                  maxZoom: 14,
                  backgroundColor: PortalColors.canvas,
                  cameraConstraint: CameraConstraint.containCenter(
                    bounds: _boxOf(_region.config.bounds, margin: 0.85),
                  ),
                  interactionOptions: const InteractionOptions(
                    flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
                  ),
                  onMapReady: () => _ready = true,
                  onPointerDown: (_, _) => _flight.stop(),
                  onPointerHover: (_, point) => _hover(point),
                  onTap: (_, point) => _tap(point),
                ),
                children: [
                  _tiles,
                  AreaLayer(
                    paths: _paths,
                    shows: (open, closest),
                    draw: (canvas, _) {
                      // Fades everything outside the region, or the open area.
                      canvas.drawPath(
                        _paths.outside(open),
                        Paint()..color = PortalColors.canvas.withValues(alpha: 0.8),
                      );
                      // Quiets the base map's own names under the areas'.
                      if (closest) return;
                      canvas.drawPath(_paths.of(open), Paint()..color = PortalColors.surface.withValues(alpha: 0.45));
                    },
                  ),
                  if (!closest) _AreaFills(paths: _paths, colours: {for (final t in areas) t.area: _fill(t)}),
                  AnimatedOpacity(
                    opacity: density ? 1 : 0,
                    duration: Motion.of(context, Motion.page),
                    child: HeatLayer(
                      cells: cells,
                      cellKm: widget.content.cellKm,
                      most: widget.content.mostInCell,
                      paths: _paths,
                      inside: open,
                    ),
                  ),
                  AreaLayer(
                    paths: _paths,
                    shows: (open, density),
                    draw: (canvas, pixel) {
                      final line = Paint()
                        ..style = PaintingStyle.stroke
                        ..strokeJoin = StrokeJoin.round
                        ..strokeWidth = (density ? 0.75 : 1) * pixel
                        ..color = density ? PortalColors.mark.withValues(alpha: 0.55) : PortalColors.surface;
                      for (final a in _region.childrenOf(open)) {
                        canvas.drawPath(_paths.of(a), line);
                      }
                      if (open == null) return;
                      canvas.drawPath(
                        _paths.of(open),
                        line
                          ..strokeWidth = 1.25 * pixel
                          ..color = PortalColors.inkMuted,
                      );
                    },
                  ),
                  if (!closest && hovered != null) _Highlight(key: ValueKey(hovered), paths: _paths, area: hovered),
                  if (!closest) _names,
                  if (closest && _hoverCell != null)
                    MapHoverCard(
                      beside: LatLngBounds.fromPoints([
                        LatLng(_hoverCell!.zone.centerLat, _hoverCell!.zone.centerLng),
                      ]),
                      child: ZoneSummary(cell: _hoverCell!),
                    ),
                  for (final t in areas)
                    if (t.area == hovered)
                      MapHoverCard(
                        beside: _boxOf(t.area.bounds),
                        child: AreaSummary(traffic: t),
                      ),
                  const MapAttribution(),
                ],
              ),
            ),
          ),
          Positioned(
            top: Gap.x2,
            left: Gap.x2,
            right: Gap.x2,
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  if (widget.toolbar != null) ...[widget.toolbar!, const SizedBox(height: Gap.x1)],
                  Wrap(spacing: Gap.x1, runSpacing: Gap.x1, children: [
                    if (open != null) _Breadcrumb(area: open, onOpen: widget.onOpen),
                    if (!closest)
                      PortalSegments(children: [
                        for (final m in MapMeasure.values)
                          PortalSegment(
                            label: m.label,
                            meaning: 'Colour ${widget.content.level.many} by ${m.meaning}',
                            selected: m == _measure,
                            onTap: () => setState(() => _measure = m),
                          ),
                      ]),
                  ]),
                ]),
              ),
              const SizedBox(width: Gap.x1),
              _MapControls(
                region: _region.name,
                besidePanel: widget.besidePanel,
                onZoom: _zoomBy,
                onHome: () => widget.content.open == null ? _frame(null) : widget.onOpen(null),
              ),
            ]),
          ),
          Positioned(
            left: Gap.x2,
            right: Gap.x2,
            // Clear of the map's credit line.
            bottom: Gap.x3,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              AnimatedSwitcher(
                duration: Motion.of(context, Motion.hover),
                layoutBuilder: (current, previous) =>
                    Stack(alignment: Alignment.bottomLeft, children: [...previous, ?current]),
                child: _Legend(
                  key: ValueKey(density ? MapMeasure.density : _measure),
                  measure: density ? MapMeasure.density : _measure,
                  content: widget.content,
                  compact: compact,
                ),
              ),
              if (widget.footer != null) ...[const SizedBox(height: Gap.x1), widget.footer!],
            ]),
          ),
          if (empty) Center(child: _NothingToShow(loading: widget.content.loading)),
        ]),
      );
    });
  }
}

/// Colours by area that melt into the next ones, as when the hours play.
class _AreaFills extends StatelessWidget {
  const _AreaFills({required this.paths, required this.colours});
  final AreaPaths paths;
  final Map<Area, Color> colours;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<_Fills>(
        tween: _FillsTween(end: _Fills(colours)),
        duration: Motion.of(context, Motion.page),
        builder: (_, fills, _) => AreaLayer(
          paths: paths,
          shows: fills,
          draw: (canvas, _) {
            for (final MapEntry(key: area, value: colour) in fills.of.entries) {
              if (colour.a > 0) canvas.drawPath(paths.of(area), Paint()..color = colour);
            }
          },
        ),
      );
}

@immutable
class _Fills {
  const _Fills(this.of);
  final Map<Area, Color> of;

  @override
  bool operator ==(Object other) => other is _Fills && mapEquals(other.of, of);

  @override
  int get hashCode => Object.hashAllUnordered(of.values);
}

class _FillsTween extends Tween<_Fills> {
  _FillsTween({super.end});

  @override
  _Fills lerp(double t) => _Fills({
        for (final MapEntry(key: area, value: to) in end!.of.entries)
          area: Color.lerp(begin!.of[area] ?? to.withValues(alpha: 0), to, t)!,
      });
}

/// The outline of the area under the pointer.
class _Highlight extends StatelessWidget {
  const _Highlight({super.key, required this.paths, required this.area});
  final AreaPaths paths;
  final Area area;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: Motion.of(context, Motion.hover),
        curve: Motion.curve,
        builder: (_, t, _) => AreaLayer(
          paths: paths,
          shows: (area, t),
          draw: (canvas, pixel) => canvas
            ..drawPath(paths.of(area), Paint()..color = PortalColors.accent.withValues(alpha: 0.06 * t))
            ..drawPath(
              paths.of(area),
              Paint()
                ..style = PaintingStyle.stroke
                ..strokeJoin = StrokeJoin.round
                ..strokeWidth = 1.5 * pixel
                ..color = PortalColors.accent.withValues(alpha: t),
            ),
        ),
      );
}

/// Area names, as many as fit without colliding. The first in the list are
/// placed first.
class _AreaNames extends StatelessWidget {
  const _AreaNames({required this.areas});
  final List<Area> areas;

  @override
  Widget build(BuildContext context) {
    final camera = MapCamera.of(context);
    final scaler = MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.4);
    const halo = Color(0xE6FFFFFF);
    final style = Theme.of(context).textTheme.labelSmall!.copyWith(
      color: PortalColors.ink,
      letterSpacing: 0,
      shadows: const [
        Shadow(color: halo, blurRadius: 2),
        Shadow(color: halo, blurRadius: 2),
        Shadow(color: halo, blurRadius: 4),
      ],
    );

    final taken = <Rect>[];
    final named = <Area>[];
    for (final area in areas) {
      final box = Rect.fromCenter(
        center: camera.latLngToScreenOffset(LatLng(area.lat, area.lng)),
        width: scaler.scale(area.name.length * 6.4 + Gap.x1),
        height: scaler.scale(18),
      );
      if (taken.any(box.overlaps)) continue;
      taken.add(box);
      named.add(area);
    }

    return IgnorePointer(
      child: MarkerLayer(markers: [
        for (final area in named)
          Marker(
            point: LatLng(area.lat, area.lng),
            width: 170,
            height: 28,
            child: Center(child: Text(area.name, style: style, textScaler: scaler, maxLines: 1)),
          ),
      ]),
    );
  }
}

/// A flat surface for anything that lies over the map.
class MapSurface extends StatelessWidget {
  const MapSurface({super.key, required this.child, this.padding = EdgeInsets.zero});
  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) => Material(
        color: PortalColors.surface,
        shape: PortalTheme.outline,
        clipBehavior: Clip.antiAlias,
        child: Padding(padding: padding, child: child),
      );
}

/// Whether the figures beside the map are open.
final mapPanelProvider = NotifierProvider<MapPanelNotifier, bool>(MapPanelNotifier.new);

class MapPanelNotifier extends Notifier<bool> {
  @override
  bool build() => true;

  void toggle() => state = !state;
}

/// The map with its figures beside it, or below it on an upright screen.
class MapWithPanel extends ConsumerWidget {
  const MapWithPanel({super.key, required this.map, required this.panel});

  /// Built with whether the panel is beside it.
  final Widget Function(bool beside) map;
  final Widget panel;

  @override
  Widget build(BuildContext context, WidgetRef ref) => LayoutBuilder(builder: (context, box) {
        if (box.maxWidth < 880 && (box.maxWidth < 600 || box.maxWidth <= box.maxHeight)) {
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            SizedBox(
              height: (box.maxHeight * 0.58).clamp(math.min(260.0, box.maxHeight * 0.75), double.infinity),
              child: map(false),
            ),
            const Divider(),
            Expanded(child: ColoredBox(color: PortalColors.surface, child: panel)),
          ]);
        }
        final open = ref.watch(mapPanelProvider);
        final wanted = MediaQuery.textScalerOf(context).scale(box.maxWidth >= 1720 ? 360 : 320);
        final width = math.min(wanted, box.maxWidth * 0.45);
        return Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Expanded(child: map(true)),
          AnimatedContainer(
            duration: Motion.of(context, Motion.page),
            curve: Motion.curve,
            width: open ? width : 0,
            clipBehavior: Clip.hardEdge,
            decoration: const BoxDecoration(color: PortalColors.surface),
            foregroundDecoration: const BoxDecoration(border: Border(left: BorderSide(color: PortalColors.line))),
            child: OverflowBox(
              alignment: Alignment.centerLeft,
              minWidth: width,
              maxWidth: width,
              child: ExcludeFocus(excluding: !open, child: ExcludeSemantics(excluding: !open, child: panel)),
            ),
          ),
        ]);
      });
}

class _MapControls extends ConsumerWidget {
  const _MapControls({required this.region, required this.besidePanel, required this.onZoom, required this.onHome});
  final String region;
  final bool besidePanel;
  final ValueChanged<double> onZoom;
  final VoidCallback onHome;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final open = ref.watch(mapPanelProvider);
    final size = PortalTheme.control;
    Widget button(IconData icon, String label, VoidCallback onTap) => Tooltip(
          message: label,
          child: InkWell(
            onTap: onTap,
            child: SizedBox(
              width: size,
              height: size,
              child: Icon(icon, size: 16, color: PortalColors.ink, semanticLabel: label),
            ),
          ),
        );
    return SizedBox(
      width: size,
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        if (besidePanel) ...[
          MapSurface(
            child: button(
              open ? Icons.chevron_right_rounded : Icons.chevron_left_rounded,
              open ? 'Hide the figures' : 'Show the figures',
              ref.read(mapPanelProvider.notifier).toggle,
            ),
          ),
          const SizedBox(height: Gap.x1),
        ],
        MapSurface(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            button(Icons.add_rounded, 'Zoom in', () => onZoom(1)),
            const Divider(),
            button(Icons.remove_rounded, 'Zoom out', () => onZoom(-1)),
            const Divider(),
            button(Icons.center_focus_strong_outlined, 'Show all of $region', onHome),
          ]),
        ),
      ]),
    );
  }
}

/// "Sri Lanka > Western > Colombo". Each larger area opens when selected.
class _Breadcrumb extends ConsumerWidget {
  const _Breadcrumb({required this.area, required this.onOpen});
  final Area area;
  final ValueChanged<Area?> onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final larger = <Area?>[null];
    for (var a = area.parent; a != null; a = a.parent) {
      larger.insert(1, a);
    }
    return MapSurface(
      padding: const EdgeInsets.symmetric(horizontal: Gap.half),
      child: Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: [
        for (final a in larger) ...[
          TextButton(onPressed: () => onOpen(a), child: Text(a?.name ?? ref.watch(regionProvider).name)),
          const Icon(Icons.chevron_right_rounded, size: 16, color: PortalColors.inkMuted),
        ],
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: Gap.x1),
          child: Text(area.name, style: theme.textTheme.titleMedium),
        ),
      ]),
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend({super.key, required this.measure, required this.content, required this.compact});
  final MapMeasure measure;
  final MapContent content;

  /// Shorter on small maps, so it does not cover the south of the region.
  final bool compact;

  static const _delays = {
    CongestionLevel.free: 'under 15% longer',
    CongestionLevel.moderate: '15 to 40%',
    CongestionLevel.heavy: '40 to 80%',
    CongestionLevel.severe: 'over 80%',
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = theme.textTheme.bodySmall;
    final density = measure == MapMeasure.density;
    final most = density ? content.mostInCell : content.mostTrips;
    final top = most < 5 ? '5' : formatCount(context, most);

    final body = measure == MapMeasure.congestion
        ? Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            for (final MapEntry(key: level, value: meaning) in _delays.entries)
              Row(mainAxisSize: MainAxisSize.min, children: [
                StatusDot(PortalColors.congestion(level)),
                const SizedBox(width: Gap.x1),
                Text(compact ? level.label : '${level.label}, $meaning', style: style),
              ]),
          ])
        : Row(mainAxisSize: MainAxisSize.min, children: [
            Text(density ? 'Low' : '5', style: style),
            const SizedBox(width: Gap.x1),
            CustomPaint(size: Size(compact ? 48 : 96, 8), painter: _RampPainter(density)),
            const SizedBox(width: Gap.x1),
            Text(density ? 'High' : top, style: style),
          ]);

    return MapSurface(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: Gap.x1),
      child: Semantics(
        label: switch (measure) {
          MapMeasure.density => 'Colour scale from low to high trip density. The busiest ${content.cellKm} km area has $top trips.',
          MapMeasure.trips => 'Colour scale, 5 to $top trips',
          MapMeasure.congestion => null,
        },
        excludeSemantics: measure != MapMeasure.congestion,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          if (!compact) ...[
            Text(
              switch (measure) {
                MapMeasure.density => 'Trip density',
                MapMeasure.trips => 'Trips per ${content.level.one}',
                MapMeasure.congestion => 'Extra travel time',
              },
              style: theme.textTheme.labelMedium,
            ),
            const SizedBox(height: Gap.half),
          ],
          body,
          if (density && !compact) ...[
            const SizedBox(height: Gap.half),
            Text('Up to $top trips in ${content.cellKm} km', style: style),
          ],
        ]),
      ),
    );
  }
}

/// The colours exactly as the map uses them, opacity included.
class _RampPainter extends CustomPainter {
  const _RampPainter(this.density);
  final bool density;

  @override
  void paint(Canvas canvas, Size size) {
    for (var x = 0.0; x < size.width; x++) {
      final t = x / (size.width - 1);
      final colour = density
          ? PortalColors.density((t - 0.18) / 0.82).withValues(alpha: DensityField.opacity(t))
          : PortalColors.quantity(t);
      canvas.drawRect(Rect.fromLTWH(x, 0, 1.2, size.height), Paint()..color = colour);
    }
  }

  @override
  bool shouldRepaint(_RampPainter old) => old.density != density;
}

class _NothingToShow extends StatelessWidget {
  const _NothingToShow({required this.loading});
  final bool loading;

  @override
  Widget build(BuildContext context) => MapSurface(
        padding: const EdgeInsets.all(Gap.x2),
        child: loading
            ? const SizedBox(width: 160, child: LinearProgressIndicator())
            : ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 240),
                child: Text(
                  'No area has 5 or more trips for these filters. Smaller groups are hidden to protect privacy.',
                  style: Theme.of(context).textTheme.bodyMedium,
                  textAlign: TextAlign.center,
                ),
              ),
      );
}
