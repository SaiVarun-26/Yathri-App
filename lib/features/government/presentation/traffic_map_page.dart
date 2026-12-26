import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';

import '../../../core/geo/base_map.dart';
import '../../trips/domain/zone.dart';
import '../domain/district.dart';
import '../domain/district_traffic.dart';
import '../domain/mobility_analytics.dart';
import '../domain/tamil_nadu.dart';
import '../providers/admin_providers.dart';
import 'portal_theme.dart';
import 'widgets/district_hover_card.dart';
import 'widgets/heat_layer.dart';
import 'widgets/portal_widgets.dart';
import 'widgets/time_slider.dart';
import 'widgets/traffic_panel.dart';

/// What the district colours stand for on the state map.
enum MapMeasure {
  trips('Trips'),
  congestion('Congestion');

  const MapMeasure(this.label);
  final String label;
}

/// The whole state by district first, then a heatmap of any one of them.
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
  static final _stateBounds = LatLngBounds(
    const LatLng(TamilNadu.south, TamilNadu.west),
    const LatLng(TamilNadu.north, TamilNadu.east),
  );

  /// Everywhere, with holes cut for the places that should stay clear.
  static const _world = [LatLng(0, 60), LatLng(30, 60), LatLng(30, 100), LatLng(0, 100)];

  static final _shapes = {
    for (final d in District.all)
      d: [
        for (final ring in d.rings) [for (final (lat, lng) in ring) LatLng(lat, lng)],
      ],
  };
  static final _everyShape = [for (final rings in _shapes.values) ...rings];

  final _map = MapController();
  late final AnimationController _flight =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 950))..addListener(_onFlight);

  LatLng _from = _stateBounds.center;
  LatLng _to = _stateBounds.center;
  double _fromZoom = 7;
  double _toZoom = 7;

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

  static LatLngBounds _boundsOf(District? district) {
    if (district == null) return _stateBounds;
    final b = district.bounds;
    return LatLngBounds(LatLng(b.south, b.west), LatLng(b.north, b.east));
  }

  /// Moves the camera so [district], or the whole state, fills the view.
  void _frame(District? district, {bool animate = true}) {
    if (!_ready) return;
    final target = CameraFit.bounds(
      bounds: _boundsOf(district),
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
    _toZoom = (camera.zoom + delta).clamp(6.0, 14.0);
    _flight.forward(from: 0);
  }

  void _hover(LatLng point, District? open, List<HeatCell> cells) {
    if (open == null) {
      final d = District.at(point.latitude, point.longitude);
      if (d != ref.read(hoveredDistrictProvider)) ref.read(hoveredDistrictProvider.notifier).set(d);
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

  void _tap(LatLng point, District? open, List<HeatCell> cells) {
    final d = District.at(point.latitude, point.longitude);
    if (d == null || d == open) return _hover(point, open, cells);
    ref.read(hoveredDistrictProvider.notifier).set(null);
    ref.read(selectedDistrictProvider.notifier).select(d);
  }

  void _leave() {
    ref.read(hoveredDistrictProvider.notifier).set(null);
    if (_hoverCell != null) setState(() => _hoverCell = null);
  }

  Color _fill(DistrictTraffic t, int scale) {
    if (!t.hasData) return PortalColors.canvas.withValues(alpha: 0.75);
    if (_measure == MapMeasure.congestion) {
      return PortalColors.congestion(t.level).withValues(alpha: t.level == null ? 0.12 : 0.62);
    }
    return PortalColors.density(math.sqrt(t.trips / scale)).withValues(alpha: 0.72);
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(selectedDistrictProvider, (_, next) {
      setState(() => _hoverCell = null);
      _frame(next);
    });
    final open = ref.watch(selectedDistrictProvider);
    final districts = ref.watch(districtTrafficProvider);
    final cells = open == null ? const <HeatCell>[] : ref.watch(districtDetailProvider(open)).heat;
    final hovered = ref.watch(hoveredDistrictProvider);
    final scale = math.max(1, ref.watch(mapScaleProvider));
    final empty = open == null ? !districts.any((d) => d.hasData) : cells.isEmpty;

    return LayoutBuilder(builder: (context, box) {
      if (_size != null && _size != box.biggest) {
        // Rotated, folded or resized: frame the same place again.
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _frame(ref.read(selectedDistrictProvider), animate: false);
        });
      }
      _size = box.biggest;

      return ClipRect(
        child: Stack(children: [
          Semantics(
            label: open == null
                ? 'Map of Tamil Nadu by district. The same figures are in the list beside it.'
                : 'Traffic heatmap of ${open.name}. The same figures are in the list beside it.',
            child: MouseRegion(
              cursor: open == null && hovered != null ? SystemMouseCursors.click : MouseCursor.defer,
              onExit: (_) => _leave(),
              child: FlutterMap(
                mapController: _map,
                options: MapOptions(
                  // Must lie inside cameraConstraint, which is checked before the fit.
                  initialCenter: _boundsOf(open).center,
                  initialZoom: 7,
                  initialCameraFit: CameraFit.bounds(bounds: _boundsOf(open), padding: const EdgeInsets.all(20)),
                  minZoom: 6,
                  maxZoom: 14,
                  backgroundColor: PortalColors.canvas,
                  cameraConstraint: CameraConstraint.containCenter(
                    bounds: LatLngBounds(const LatLng(7.2, 75.4), const LatLng(14.4, 81.2)),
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
                      // Fades everything outside the state, or the open district.
                      Polygon(
                        points: _world,
                        holePointsList: open == null ? _everyShape : _shapes[open]!,
                        color: PortalColors.canvas.withValues(alpha: 0.72),
                      ),
                      if (open == null)
                        for (final t in districts)
                          for (final ring in _shapes[t.district]!) ...[
                            // Quiets the base map's own labels under the colour.
                            Polygon(points: ring, color: PortalColors.surface.withValues(alpha: 0.6)),
                            Polygon(
                              points: ring,
                              color: _fill(t, scale),
                              borderColor: PortalColors.surface,
                              borderStrokeWidth: 1,
                            ),
                          ],
                      for (final ring in _shapes[open ?? hovered] ?? const <List<LatLng>>[])
                        Polygon(
                          points: ring,
                          borderColor: PortalColors.ink.withValues(alpha: open == null ? 1 : 0.55),
                          borderStrokeWidth: open == null ? 2.2 : 1.4,
                        ),
                    ],
                  ),
                  if (open == null)
                    _DistrictNames(districts: districts)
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
                  if (open != null && _hoverCell != null)
                    MapHoverCard(
                      position: LatLng(_hoverCell!.zone.centerLat, _hoverCell!.zone.centerLng),
                      child: ZoneSummary(cell: _hoverCell!),
                    ),
                  if (open == null && hovered != null)
                    for (final t in districts)
                      if (t.district == hovered)
                        MapHoverCard(
                          position: LatLng(hovered.lat, hovered.lng),
                          child: DistrictSummary(
                            traffic: t,
                            today: ref.watch(districtTodayProvider)[hovered] ?? 0,
                          ),
                        ),
                  const MapAttribution(),
                ],
              ),
            ),
          ),
          Positioned(top: 12, right: 12, child: _MapControls(onZoom: _zoomBy, onHome: _goHome)),
          Positioned(
            top: 12,
            left: 12,
            child: open != null
                ? _Breadcrumb(district: open)
                : _MeasureSwitch(selected: _measure, onChanged: (m) => setState(() => _measure = m)),
          ),
          Positioned(
            left: 12,
            bottom: 12,
            child: open == null && _measure == MapMeasure.congestion
                ? _CongestionLegend(compact: box.maxWidth < 500)
                : _DensityLegend(compact: box.maxWidth < 500, most: scale, perZone: open != null),
          ),
          if (empty) const Center(child: _NothingToShow()),
        ]),
      );
    });
  }

  void _goHome() {
    if (ref.read(selectedDistrictProvider) == null) {
      _frame(null);
    } else {
      ref.read(selectedDistrictProvider.notifier).select(null);
    }
  }
}

/// District names, as many as fit without colliding. The busiest go first, so
/// they keep their names on small maps.
class _DistrictNames extends StatelessWidget {
  const _DistrictNames({required this.districts});
  final List<DistrictTraffic> districts;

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
    final named = <District>[];
    for (final t in districts) {
      final d = t.district;
      final box = Rect.fromCenter(
        center: camera.latLngToScreenOffset(LatLng(d.lat, d.lng)),
        width: scaler.scale(d.name.length * 6.2 + 4),
        height: scaler.scale(17),
      );
      if (taken.any(box.overlaps)) continue;
      taken.add(box);
      named.add(d);
    }

    return IgnorePointer(
      child: MarkerLayer(markers: [
        for (final d in named)
          Marker(
            point: LatLng(d.lat, d.lng),
            width: 170,
            height: 28,
            child: Center(child: Text(d.name, style: style, textScaler: scaler, maxLines: 1)),
          ),
      ]),
    );
  }
}

class _MeasureSwitch extends StatelessWidget {
  const _MeasureSwitch({required this.selected, required this.onChanged});
  final MapMeasure selected;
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
            label: 'Colour districts by ${m.label.toLowerCase()}',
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
  const _MapControls({required this.onZoom, required this.onHome});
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
          button(Icons.home_outlined, 'Show all of Tamil Nadu', onHome),
        ]),
      ),
    );
  }
}

class _Breadcrumb extends ConsumerWidget {
  const _Breadcrumb({required this.district});
  final District district;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    return _Floating(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          TextButton(
            onPressed: () => ref.read(selectedDistrictProvider.notifier).select(null),
            child: const Text('Tamil Nadu'),
          ),
          const Icon(Icons.chevron_right_rounded, size: 18, color: PortalColors.inkMuted),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Text(district.name, style: theme.textTheme.titleMedium),
          ),
        ]),
      ),
    );
  }
}

class _DensityLegend extends StatelessWidget {
  const _DensityLegend({required this.compact, required this.most, required this.perZone});

  /// One line on small maps, so it does not cover the south of the state.
  final bool compact;

  /// Trips the strongest colour stands for.
  final int most;
  final bool perZone;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodySmall;
    final top = most < 5 ? '5' : formatCount(most);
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
          Text(perZone ? 'Trips per 1 km area' : 'Trips per district',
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
