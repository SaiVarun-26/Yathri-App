import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';

import '../../../core/geo/base_map.dart';
import '../../trips/domain/zone.dart';
import '../domain/city_traffic.dart';
import '../domain/mobility_analytics.dart';
import '../domain/tamil_nadu.dart';
import '../domain/tamil_nadu_outline.dart';
import '../providers/admin_providers.dart';
import 'portal_theme.dart';
import 'widgets/city_hover_card.dart';
import 'widgets/heat_layer.dart';
import 'widgets/traffic_panel.dart';

/// The portal's main page: the whole state first, then any city in detail.
class TrafficMapPage extends StatelessWidget {
  const TrafficMapPage({super.key});

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final beside = box.maxWidth >= 900 || (box.maxWidth >= 600 && box.maxWidth > box.maxHeight);
        const map = _TrafficMap(key: ValueKey('map'));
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
          SizedBox(height: (box.maxHeight * 0.52).clamp(math.min(220, box.maxHeight * 0.7), double.infinity), child: map),
          const Divider(),
          const Expanded(child: panel),
        ]);
      });
}

class _TrafficMap extends ConsumerStatefulWidget {
  const _TrafficMap({super.key});

  @override
  ConsumerState<_TrafficMap> createState() => _TrafficMapState();
}

class _TrafficMapState extends ConsumerState<_TrafficMap> with SingleTickerProviderStateMixin {
  static final _stateBounds = LatLngBounds(
    const LatLng(TamilNadu.south, TamilNadu.west),
    const LatLng(TamilNadu.north, TamilNadu.east),
  );
  static final _outline = [for (final (lat, lng) in tamilNaduOutline) LatLng(lat, lng)];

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

  static LatLngBounds _boundsOf(City? city) {
    if (city == null) return _stateBounds;
    final dLat = city.radiusKm * 0.8 / 111;
    final dLng = dLat / math.cos(city.lat * math.pi / 180);
    return LatLngBounds(
      LatLng(city.lat - dLat, city.lng - dLng),
      LatLng(city.lat + dLat, city.lng + dLng),
    );
  }

  /// Moves the camera so [city], or the whole state, fills the view.
  void _frame(City? city, {bool animate = true}) {
    if (!_ready) return;
    final target = CameraFit.bounds(
      bounds: _boundsOf(city),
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

  void _hoverZone(LatLng point, List<HeatCell> cells) {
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

  @override
  Widget build(BuildContext context) {
    ref.listen(selectedCityProvider, (_, next) {
      setState(() => _hoverCell = null);
      _frame(next);
    });
    final city = ref.watch(selectedCityProvider);
    final cities = ref.watch(cityTrafficProvider);
    final cells = city == null ? const <HeatCell>[] : ref.watch(cityDetailProvider(city)).heat;
    final hovered = ref.watch(hoveredCityProvider);

    // Square root, or the busiest place would flatten every other one.
    final List<HeatPoint> points;
    if (city == null) {
      final max = cities.isEmpty ? 0 : cities.first.trips;
      points = [
        for (final c in cities)
          if (c.hasData) HeatPoint(LatLng(c.city.lat, c.city.lng), math.sqrt(c.trips / max)),
      ];
    } else {
      final max = cells.isEmpty ? 0 : cells.first.weight;
      points = [
        for (final c in cells)
          HeatPoint(LatLng(c.zone.centerLat, c.zone.centerLng), math.sqrt(c.weight / max)),
      ];
    }

    return LayoutBuilder(builder: (context, box) {
      if (_size != null && _size != box.biggest) {
        // Rotated, folded or resized: frame the same place again.
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _frame(ref.read(selectedCityProvider), animate: false);
        });
      }
      _size = box.biggest;

      return ClipRect(
        child: Stack(children: [
          Semantics(
            label: city == null
                ? 'Map of traffic across Tamil Nadu. The same figures are in the list beside it.'
                : 'Traffic heatmap of ${city.name}. The same figures are in the list beside it.',
            child: FlutterMap(
              mapController: _map,
              options: MapOptions(
                // Must lie inside cameraConstraint, which is checked before the fit.
                initialCenter: _boundsOf(city).center,
                initialZoom: 7,
                initialCameraFit: CameraFit.bounds(
                  bounds: _boundsOf(city),
                  padding: const EdgeInsets.all(20),
                ),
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
                onPointerHover: (_, point) => _hoverZone(point, cells),
                onTap: (_, point) => _hoverZone(point, cells),
              ),
              children: [
                BaseMap.mutedTiles(packageName: 'in.yathri.admin'),
                PolygonLayer(
                  polygons: [
                    // Fades everything outside the state.
                    Polygon(
                      points: const [LatLng(0, 60), LatLng(30, 60), LatLng(30, 100), LatLng(0, 100)],
                      holePointsList: [_outline],
                      color: PortalColors.canvas.withValues(alpha: 0.72),
                    ),
                    Polygon(
                      points: _outline,
                      // Quiets the base map's own labels, which would clash with
                      // the city names, until a city is opened.
                      color: city == null ? PortalColors.surface.withValues(alpha: 0.55) : null,
                      borderColor: PortalColors.inkMuted.withValues(alpha: 0.7),
                      borderStrokeWidth: 1.2,
                    ),
                  ],
                ),
                // Fades in again whenever the place or the filters change.
                TweenAnimationBuilder<double>(
                  key: ValueKey((city, ref.watch(trafficFilterProvider))),
                  tween: Tween(begin: 0, end: 1),
                  duration: const Duration(milliseconds: 600),
                  curve: Curves.easeOut,
                  builder: (_, opacity, _) => HeatLayer(
                    points: points,
                    opacity: opacity,
                    radiusMeters: city == null ? 26000 : 1150,
                    minRadius: city == null ? 18 : 15,
                    maxRadius: city == null ? 80 : 110,
                  ),
                ),
                if (city == null)
                  _CityMarkers(cities: cities, hovered: hovered)
                else if (_hoverCell != null)
                  MapHoverCard(
                    position: LatLng(_hoverCell!.zone.centerLat, _hoverCell!.zone.centerLng),
                    child: ZoneSummary(cell: _hoverCell!),
                  ),
                if (city == null && hovered != null)
                  for (final c in cities)
                    if (c.city == hovered)
                      MapHoverCard(
                        position: LatLng(c.city.lat, c.city.lng),
                        child: CitySummary(traffic: c),
                      ),
                const MapAttribution(),
              ],
            ),
          ),
          Positioned(top: 12, right: 12, child: _MapControls(onZoom: _zoomBy, onHome: _goHome)),
          if (city != null) Positioned(top: 12, left: 12, child: _Breadcrumb(city: city)),
          Positioned(left: 12, bottom: 12, child: _Legend(compact: box.maxWidth < 500)),
          if (points.isEmpty) const Center(child: _NothingToShow()),
        ]),
      );
    });
  }

  void _goHome() {
    if (ref.read(selectedCityProvider) == null) {
      _frame(null);
    } else {
      ref.read(selectedCityProvider.notifier).select(null);
    }
  }
}

/// A dot per city, with as many names as fit without colliding.
class _CityMarkers extends ConsumerWidget {
  const _CityMarkers({required this.cities, required this.hovered});
  final List<CityTraffic> cities;
  final City? hovered;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final camera = MapCamera.of(context);
    final scaler = MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.4);
    final style = Theme.of(context).textTheme.bodySmall!.copyWith(
      color: PortalColors.ink,
      fontWeight: FontWeight.w600,
      shadows: const [
        Shadow(color: Colors.white, blurRadius: 3),
        Shadow(color: Colors.white, blurRadius: 3),
        Shadow(color: Colors.white, blurRadius: 6),
      ],
    );

    // Busiest first, so the biggest cities keep their names on small maps.
    final taken = <Rect>[];
    final named = <City>{};
    for (final c in cities) {
      final at = camera.latLngToScreenOffset(LatLng(c.city.lat, c.city.lng));
      final box = Rect.fromCenter(
        center: at.translate(0, 18),
        width: scaler.scale(c.city.name.length * 6.8 + 6),
        height: scaler.scale(34),
      );
      if (taken.any(box.overlaps)) continue;
      taken.add(box);
      named.add(c.city);
    }

    return MarkerLayer(markers: [
      for (final c in cities)
        if (named.contains(c.city))
          Marker(
            point: LatLng(c.city.lat, c.city.lng),
            width: 170,
            height: 48,
            alignment: Alignment.bottomCenter,
            child: IgnorePointer(
              child: Padding(
                padding: const EdgeInsets.only(top: 9),
                child: Text(c.city.name, style: style, textScaler: scaler, textAlign: TextAlign.center, maxLines: 1),
              ),
            ),
          ),
      for (final c in cities)
        Marker(
          point: LatLng(c.city.lat, c.city.lng),
          width: 44,
          height: 44,
          child: Semantics(
            button: true,
            label: '${c.city.name}, ${c.hasData ? '${c.trips} trips' : 'fewer than 5 trips'}. Open city.',
            child: MouseRegion(
              cursor: SystemMouseCursors.click,
              onEnter: (_) => ref.read(hoveredCityProvider.notifier).set(c.city),
              onExit: (_) => ref.read(hoveredCityProvider.notifier).clear(c.city),
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  ref.read(hoveredCityProvider.notifier).clear(c.city);
                  ref.read(selectedCityProvider.notifier).select(c.city);
                },
                child: Center(
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 160),
                    width: hovered == c.city ? 16 : 9,
                    height: hovered == c.city ? 16 : 9,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: c.hasData ? PortalColors.ink : PortalColors.inkMuted,
                      border: Border.all(color: Colors.white, width: 1.5),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
    ]);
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
  const _Breadcrumb({required this.city});
  final City city;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    return _Floating(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          TextButton(
            onPressed: () => ref.read(selectedCityProvider.notifier).select(null),
            child: const Text('Tamil Nadu'),
          ),
          const Icon(Icons.chevron_right_rounded, size: 18, color: PortalColors.inkMuted),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Text(city.name, style: theme.textTheme.titleMedium),
          ),
        ]),
      ),
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend({required this.compact});

  /// One line on small maps, so it does not cover the south of the state.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (compact) {
      return _Floating(
        child: Semantics(
          label: 'Traffic density, low to high',
          excludeSemantics: true,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Text('Low', style: theme.textTheme.bodySmall),
              Container(
                width: 40,
                height: 8,
                margin: const EdgeInsets.symmetric(horizontal: 6),
                decoration: BoxDecoration(
                  gradient: PortalColors.densityGradient,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Text('High', style: theme.textTheme.bodySmall),
            ]),
          ),
        ),
      );
    }
    return _Floating(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          Text('Traffic density', style: theme.textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w600)),
          const SizedBox(height: 5),
          Container(
            width: 132,
            height: 8,
            decoration: BoxDecoration(
              gradient: PortalColors.densityGradient,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(height: 3),
          SizedBox(
            width: 132,
            child: Row(children: [
              Expanded(child: Text('Low', style: theme.textTheme.bodySmall)),
              Text('High', style: theme.textTheme.bodySmall),
            ]),
          ),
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
