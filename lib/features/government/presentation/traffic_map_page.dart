import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';

import '../../../core/geo/base_map.dart';
import '../../trips/domain/zone.dart';
import '../domain/area_traffic.dart';
import '../domain/mobility_analytics.dart';
import '../domain/region.dart';
import '../domain/region_config.dart';
import '../providers/admin_providers.dart';
import 'portal_theme.dart';
import 'widgets/area_hover_card.dart';
import 'widgets/heat_layer.dart';
import 'widgets/portal_widgets.dart';
import 'widgets/time_slider.dart';
import 'widgets/traffic_panel.dart';

/// What the colours stand for before the closest view.
enum MapMeasure {
  trips('Trips'),
  congestion('Congestion');

  const MapMeasure(this.label);
  final String label;
}

/// The whole region by its largest areas first, then one level down at a time,
/// and a heatmap of the smallest. The levels come from the region's config.
class TrafficMapPage extends StatelessWidget {
  const TrafficMapPage({super.key});

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final beside = box.maxWidth >= 900 || (box.maxWidth >= 600 && box.maxWidth > box.maxHeight);
        const map = Column(key: ValueKey('map'), children: [Expanded(child: _TrafficMap()), TimeSlider()]);
        const panel = TrafficPanel(key: ValueKey('panel'));
        if (beside) {
          final width = math.min(MediaQuery.textScalerOf(context).scale(340), box.maxWidth * 0.45);
          return Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Expanded(child: map),
            const VerticalDivider(width: 1),
            SizedBox(width: width, child: panel),
          ]);
        }
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          SizedBox(height: (box.maxHeight * 0.58).clamp(math.min(260, box.maxHeight * 0.75), double.infinity), child: map),
          const Divider(),
          const Expanded(child: panel),
        ]);
      });
}

class _TrafficMap extends ConsumerStatefulWidget {
  const _TrafficMap();

  @override
  ConsumerState<_TrafficMap> createState() => _TrafficMapState();
}

class _TrafficMapState extends ConsumerState<_TrafficMap> with SingleTickerProviderStateMixin {
  late final Region _region = ref.read(regionProvider);
  late final LatLngBounds _regionBounds = _boxOf(_region.config.bounds);

  /// Far beyond every edge of the screen, with holes cut for the places that
  /// should stay clear.
  late final List<LatLng> _world = () {
    final b = _boxOf(_region.config.bounds, margin: 20);
    return [b.southWest, b.northWest, b.northEast, b.southEast];
  }();

  late final _shapes = {
    for (final a in _region.areas)
      a: [
        for (final ring in a.rings) [for (final (lat, lng) in ring) LatLng(lat, lng)],
      ],
  };
  late final _outline = [for (final a in _region.childrenOf(null)) ..._shapes[a]!];

  final _map = MapController();
  late final AnimationController _flight =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 950))..addListener(_onFlight);

  late LatLng _from = _regionBounds.center;
  late LatLng _to = _from;
  late double _fromZoom = _region.config.defaultZoom;
  late double _toZoom = _fromZoom;

  bool _ready = false;
  Size? _size;
  HeatCell? _hoverCell;
  MapMeasure _measure = MapMeasure.trips;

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

  LatLngBounds _boundsOf(Area? area) => area == null ? _regionBounds : _boxOf(area.bounds);

  double get _minZoom => _region.config.defaultZoom - 1;

  /// Moves the camera so [area], or the whole region, fills the view.
  void _frame(Area? area, {bool animate = true}) {
    if (!_ready) return;
    final target = CameraFit.bounds(
      bounds: _boundsOf(area),
      padding: const EdgeInsets.all(20),
      maxZoom: 13,
    ).fit(_map.camera);
    if (!animate || MediaQuery.disableAnimationsOf(context)) {
      _flight.stop();
      _map.move(target.center, target.zoom);
      return;
    }
    _from = _map.camera.center;
    _fromZoom = _map.camera.zoom;
    _to = target.center;
    _toZoom = target.zoom;
    _flight.forward(from: 0);
  }

  void _zoomBy(double delta) {
    final camera = _map.camera;
    _from = _to = camera.center;
    _fromZoom = camera.zoom;
    _toZoom = (camera.zoom + delta).clamp(_minZoom, 14.0);
    _flight.forward(from: 0);
  }

  /// The area a point on the map stands for: one of those inside [open], or
  /// a neighbour of [open] when the point is outside it.
  Area? _areaAt(LatLng point, Area? open) {
    final smallest = _region.at(point.latitude, point.longitude);
    if (smallest == null || open == null) return smallest?.atLevel(0);
    return smallest.isWithin(open)
        ? smallest.atLevel(open.level + 1) ?? open
        : smallest.atLevel(open.level);
  }

  void _hover(LatLng point, Area? open, List<HeatCell> cells) {
    if (_region.childrenOf(open).isNotEmpty) {
      final area = _areaAt(point, open);
      if (area != ref.read(hoveredAreaProvider)) ref.read(hoveredAreaProvider.notifier).set(area);
      return;
    }
    final zone = Zone.fromLatLng(point.latitude, point.longitude);
    HeatCell? hit;
    for (final c in cells) {
      if (c.zone == zone) {
        hit = c;
        break;
      }
    }
    if (hit?.zone != _hoverCell?.zone) setState(() => _hoverCell = hit);
  }

  void _tap(LatLng point, Area? open, List<HeatCell> cells) {
    final area = _areaAt(point, open);
    if (area == null || area == open) return _hover(point, open, cells);
    ref.read(hoveredAreaProvider.notifier).set(null);
    ref.read(selectedAreaProvider.notifier).select(area);
  }

  void _leave() {
    ref.read(hoveredAreaProvider.notifier).set(null);
    if (_hoverCell != null) setState(() => _hoverCell = null);
  }

  Color _fill(AreaTraffic t, int scale) {
    if (!t.hasData) return PortalColors.canvas.withValues(alpha: 0.75);
    if (_measure == MapMeasure.congestion) {
      return PortalColors.congestion(t.level).withValues(alpha: t.level == null ? 0.12 : 0.62);
    }
    return PortalColors.density(math.sqrt(t.trips / scale)).withValues(alpha: 0.72);
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(selectedAreaProvider, (_, next) {
      setState(() => _hoverCell = null);
      _frame(next);
    });
    final open = ref.watch(selectedAreaProvider);
    final level = _region.levelInside(open);
    final inside = _region.childrenOf(open);
    // The smallest areas have nothing inside them but the heatmap.
    final closest = inside.isEmpty;
    final areas = closest ? const <AreaTraffic>[] : ref.watch(areaTrafficProvider(open));
    final cells = closest ? ref.watch(areaDetailProvider(open!)).heat : const <HeatCell>[];
    final hovered = ref.watch(hoveredAreaProvider);
    final scale = math.max(1, ref.watch(mapScaleProvider));
    final empty = closest ? cells.isEmpty : !areas.any((a) => a.hasData);

    return LayoutBuilder(builder: (context, box) {
      if (_size != null && _size != box.biggest) {
        // Rotated, folded or resized: frame the same place again.
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _frame(ref.read(selectedAreaProvider), animate: false);
        });
      }
      _size = box.biggest;

      return ClipRect(
        child: Stack(children: [
          Semantics(
            label: closest
                ? 'Traffic heatmap of ${open!.name}. The same figures are in the list beside it.'
                : 'Map of ${open?.name ?? _region.name} by ${level.one}. The same figures are in the list beside it.',
            child: MouseRegion(
              cursor: !closest && hovered != null ? SystemMouseCursors.click : MouseCursor.defer,
              onExit: (_) => _leave(),
              child: FlutterMap(
                mapController: _map,
                options: MapOptions(
                  // Must lie inside cameraConstraint, which is checked before the fit.
                  initialCenter: _boundsOf(open).center,
                  initialZoom: _region.config.defaultZoom,
                  initialCameraFit: CameraFit.bounds(bounds: _boundsOf(open), padding: const EdgeInsets.all(20)),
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
                  onPointerHover: (_, point) => _hover(point, open, cells),
                  onTap: (_, point) => _tap(point, open, cells),
                ),
                children: [
                  BaseMap.mutedTiles(packageName: 'in.yathri.admin'),
                  PolygonLayer(
                    polygons: [
                      // Fades everything outside the region, or the open area.
                      Polygon(
                        points: _world,
                        holePointsList: open == null ? _outline : _shapes[open]!,
                        color: PortalColors.canvas.withValues(alpha: 0.72),
                      ),
                      for (final t in areas)
                        for (final ring in _shapes[t.area]!) ...[
                          // Quiets the base map's own labels under the colour.
                          Polygon(points: ring, color: PortalColors.surface.withValues(alpha: 0.6)),
                          Polygon(
                            points: ring,
                            color: _fill(t, scale),
                            borderColor: PortalColors.surface,
                            borderStrokeWidth: 1,
                          ),
                        ],
                      for (final ring in _shapes[open] ?? const <List<LatLng>>[])
                        Polygon(
                          points: ring,
                          borderColor: PortalColors.ink.withValues(alpha: 0.55),
                          borderStrokeWidth: 1.4,
                        ),
                      if (!closest)
                        for (final ring in _shapes[hovered] ?? const <List<LatLng>>[])
                          Polygon(points: ring, borderColor: PortalColors.ink, borderStrokeWidth: 2.2),
                    ],
                  ),
                  if (!closest)
                    _AreaNames(areas: areas)
                  else
                    AnimatedSwitcher(
                      duration: MediaQuery.disableAnimationsOf(context)
                          ? Duration.zero
                          : const Duration(milliseconds: 450),
                      layoutBuilder: (current, previous) =>
                          Stack(fit: StackFit.expand, children: [...previous, ?current]),
                      child: HeatLayer(
                        key: ValueKey((open, ref.watch(trafficFilterProvider))),
                        points: [
                          // Square root, or the busiest place would flatten
                          // every other one.
                          for (final c in cells)
                            HeatPoint(
                              LatLng(c.zone.centerLat, c.zone.centerLng),
                              math.min(1, math.sqrt(c.weight / scale)),
                            ),
                        ],
                        radiusMeters: 1150,
                        minRadius: 13,
                        maxRadius: 110,
                      ),
                    ),
                  if (closest && _hoverCell != null)
                    MapHoverCard(
                      position: LatLng(_hoverCell!.zone.centerLat, _hoverCell!.zone.centerLng),
                      child: ZoneSummary(cell: _hoverCell!),
                    ),
                  for (final t in areas)
                    if (t.area == hovered)
                      MapHoverCard(
                        position: LatLng(t.area.lat, t.area.lng),
                        child: AreaSummary(
                          traffic: t,
                          today: ref.watch(areaTodayProvider(t.area.level))[t.area] ?? 0,
                        ),
                      ),
                  const MapAttribution(),
                ],
              ),
            ),
          ),
          Positioned(top: 12, right: 12, child: _MapControls(region: _region.name, onZoom: _zoomBy, onHome: _goHome)),
          Positioned(
            top: 12,
            left: 12,
            // Kept clear of the zoom buttons on small maps.
            right: 64,
            child: Align(
              alignment: Alignment.topLeft,
              child: Wrap(spacing: 8, runSpacing: 8, children: [
                if (open != null) _Breadcrumb(area: open),
                if (!closest)
                  _MeasureSwitch(
                    selected: _measure,
                    areas: level.many,
                    onChanged: (m) => setState(() => _measure = m),
                  ),
              ]),
            ),
          ),
          Positioned(
            left: 12,
            bottom: 12,
            child: !closest && _measure == MapMeasure.congestion
                ? _CongestionLegend(compact: box.maxWidth < 500)
                : _DensityLegend(compact: box.maxWidth < 500, most: scale, per: closest ? '1 km area' : level.one),
          ),
          if (empty) const Center(child: _NothingToShow()),
        ]),
      );
    });
  }

  void _goHome() {
    if (ref.read(selectedAreaProvider) == null) {
      _frame(null);
    } else {
      ref.read(selectedAreaProvider.notifier).select(null);
    }
  }
}

/// Area names, as many as fit without colliding. The busiest go first, so
/// they keep their names on small maps.
class _AreaNames extends StatelessWidget {
  const _AreaNames({required this.areas});
  final List<AreaTraffic> areas;

  @override
  Widget build(BuildContext context) {
    final camera = MapCamera.of(context);
    final scaler = MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.4);
    final style = Theme.of(context).textTheme.bodySmall!.copyWith(
      fontSize: 11.5,
      color: PortalColors.ink,
      fontWeight: FontWeight.w600,
      shadows: const [
        Shadow(color: Colors.white, blurRadius: 3),
        Shadow(color: Colors.white, blurRadius: 3),
        Shadow(color: Colors.white, blurRadius: 6),
      ],
    );

    final taken = <Rect>[];
    final named = <Area>[];
    for (final AreaTraffic(:area) in areas) {
      final box = Rect.fromCenter(
        center: camera.latLngToScreenOffset(LatLng(area.lat, area.lng)),
        width: scaler.scale(area.name.length * 6.2 + 4),
        height: scaler.scale(17),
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

class _MeasureSwitch extends StatelessWidget {
  const _MeasureSwitch({required this.selected, required this.areas, required this.onChanged});
  final MapMeasure selected;

  /// What is being coloured: "districts".
  final String areas;
  final ValueChanged<MapMeasure> onChanged;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodyMedium;
    return _Floating(
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        for (final m in MapMeasure.values)
          Semantics(
            button: true,
            selected: m == selected,
            label: 'Colour $areas by ${m.label.toLowerCase()}',
            excludeSemantics: true,
            child: InkWell(
              onTap: () => onChanged(m),
              child: Container(
                color: m == selected ? PortalColors.accent : null,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                child: Text(
                  m.label,
                  style: style?.copyWith(
                    color: m == selected ? Colors.white : PortalColors.ink,
                    fontWeight: m == selected ? FontWeight.w600 : FontWeight.w500,
                  ),
                ),
              ),
            ),
          ),
      ]),
    );
  }
}

class _MapControls extends StatelessWidget {
  const _MapControls({required this.region, required this.onZoom, required this.onHome});
  final String region;
  final ValueChanged<double> onZoom;
  final VoidCallback onHome;

  @override
  Widget build(BuildContext context) {
    Widget button(IconData icon, String label, VoidCallback onTap) => Tooltip(
          message: label,
          child: InkWell(
            onTap: onTap,
            child: SizedBox(
              width: 40,
              height: 40,
              child: Icon(icon, size: 20, color: PortalColors.ink, semanticLabel: label),
            ),
          ),
        );
    return _Floating(
      child: SizedBox(
        width: 40,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          button(Icons.add_rounded, 'Zoom in', () => onZoom(1)),
          const Divider(),
          button(Icons.remove_rounded, 'Zoom out', () => onZoom(-1)),
          const Divider(),
          button(Icons.home_outlined, 'Show all of $region', onHome),
        ]),
      ),
    );
  }
}

/// "Sri Lanka > Western > Colombo". Each larger area opens when selected.
class _Breadcrumb extends ConsumerWidget {
  const _Breadcrumb({required this.area});
  final Area area;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final larger = <Area?>[null];
    for (var a = area.parent; a != null; a = a.parent) {
      larger.insert(1, a);
    }
    return _Floating(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: [
          for (final a in larger) ...[
            TextButton(
              onPressed: () => ref.read(selectedAreaProvider.notifier).select(a),
              child: Text(a?.name ?? ref.watch(regionProvider).name),
            ),
            const Icon(Icons.chevron_right_rounded, size: 18, color: PortalColors.inkMuted),
          ],
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Text(area.name, style: theme.textTheme.titleMedium),
          ),
        ]),
      ),
    );
  }
}

class _DensityLegend extends StatelessWidget {
  const _DensityLegend({required this.compact, required this.most, required this.per});

  /// One line on small maps, so it does not cover the south of the region.
  final bool compact;

  /// Trips the strongest colour stands for.
  final int most;

  /// "district" or "1 km area".
  final String per;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodySmall;
    final top = most < 5 ? '5' : formatCount(context, most);
    Widget ramp(double width) => Container(
          width: width,
          height: 8,
          decoration: BoxDecoration(gradient: PortalColors.densityGradient, borderRadius: BorderRadius.circular(2)),
        );
    if (compact) {
      return _Floating(
        child: Semantics(
          label: 'Colour scale, 5 to $top trips',
          excludeSemantics: true,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Text('5', style: style),
              Padding(padding: const EdgeInsets.symmetric(horizontal: 6), child: ramp(40)),
              Text(top, style: style),
            ]),
          ),
        ),
      );
    }
    return _Floating(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          Text('Trips per $per',
              style: style?.copyWith(fontWeight: FontWeight.w600)),
          const SizedBox(height: 5),
          ramp(132),
          const SizedBox(height: 3),
          SizedBox(
            width: 132,
            child: Row(children: [Expanded(child: Text('5', style: style)), Text(top, style: style)]),
          ),
        ]),
      ),
    );
  }
}

class _CongestionLegend extends StatelessWidget {
  const _CongestionLegend({required this.compact});
  final bool compact;

  static const _meaning = {
    CongestionLevel.free: 'under 15% longer',
    CongestionLevel.moderate: '15 to 40%',
    CongestionLevel.heavy: '40 to 80%',
    CongestionLevel.severe: 'over 80%',
  };

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodySmall;
    return _Floating(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          if (!compact) ...[
            Text('Extra travel time', style: style?.copyWith(fontWeight: FontWeight.w600)),
            const SizedBox(height: 4),
          ],
          for (final MapEntry(key: level, value: meaning) in _meaning.entries)
            Row(mainAxisSize: MainAxisSize.min, children: [
              Container(width: 10, height: 10, color: PortalColors.congestion(level).withValues(alpha: 0.75)),
              const SizedBox(width: 6),
              Text(compact ? level.label : '${level.label}, $meaning', style: style),
            ]),
        ]),
      ),
    );
  }
}

class _NothingToShow extends ConsumerWidget {
  const _NothingToShow();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final loading = ref.watch(adminTripsProvider).isLoading;
    return _Floating(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: loading
            ? const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2.5))
            : ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 240),
                child: Text(
                  'No area has 5 or more trips for these filters. Smaller groups are hidden to protect privacy.',
                  style: Theme.of(context).textTheme.bodyMedium,
                  textAlign: TextAlign.center,
                ),
              ),
      ),
    );
  }
}

class _Floating extends StatelessWidget {
  const _Floating({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Material(
        color: PortalColors.surface.withValues(alpha: 0.96),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(4),
          side: const BorderSide(color: PortalColors.line),
        ),
        clipBehavior: Clip.antiAlias,
        child: child,
      );
}
