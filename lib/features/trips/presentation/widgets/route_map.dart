import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../../../core/geo/base_map.dart';
import '../../../../core/theme/app_colors.dart';

/// A route, or a trip in progress, on a map. Tiles are kept on the phone by
/// flutter_map once they have been seen.
class RouteMap extends StatefulWidget {
  const RouteMap({
    super.key,
    this.route = const [],
    this.live,
    this.interactive = true,
    this.padding = const EdgeInsets.all(40),
    this.fallbackCenter = const LatLng(13.0827, 80.2707), // Chennai
  });

  final List<LatLng> route;

  /// Where the person is now. The map follows it until they move the map.
  final LatLng? live;
  final bool interactive;

  /// Parts of the map that something else covers. The route is fitted into the
  /// rest.
  final EdgeInsets padding;
  final LatLng fallbackCenter;

  @override
  State<RouteMap> createState() => _RouteMapState();
}

class _RouteMapState extends State<RouteMap> with SingleTickerProviderStateMixin {
  final _controller = MapController();
  late final _glide = AnimationController(vsync: this, duration: const Duration(milliseconds: 700))..addListener(_step);
  late final _ease = CurvedAnimation(parent: _glide, curve: Curves.easeInOutCubic);
  LatLng? _from;
  LatLng? _to;
  bool _ready = false;

  /// True once the person has moved the map themselves.
  bool _moved = false;

  @override
  void dispose() {
    _ease.dispose();
    _glide.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(RouteMap old) {
    super.didUpdateWidget(old);
    final live = widget.live;
    if (live != null && live != old.live && _ready && !_moved) _glideTo(live);
  }

  void _glideTo(LatLng target) {
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.move(target, _controller.camera.zoom);
      return;
    }
    _from = _controller.camera.center;
    _to = target;
    _glide.forward(from: 0);
  }

  void _step() {
    final (from, to) = (_from, _to);
    if (from == null || to == null) return;
    final t = _ease.value;
    _controller.move(
      LatLng(from.latitude + (to.latitude - from.latitude) * t, from.longitude + (to.longitude - from.longitude) * t),
      _controller.camera.zoom,
    );
  }

  CameraFit get _fit => CameraFit.coordinates(coordinates: widget.route, padding: widget.padding, maxZoom: 17);

  /// Back to the whole route, or to where the person is.
  void _reset() {
    setState(() => _moved = false);
    final live = widget.live;
    if (live != null) {
      _glideTo(live);
    } else if (widget.route.length >= 2) {
      _controller.fitCamera(_fit);
    }
  }

  @override
  Widget build(BuildContext context) {
    final route = widget.route;
    final live = widget.live;
    final map = FlutterMap(
      mapController: _controller,
      options: MapOptions(
        initialCenter: live ?? (route.isNotEmpty ? route.last : widget.fallbackCenter),
        initialZoom: 15,
        initialCameraFit: route.length >= 2 && live == null ? _fit : null,
        backgroundColor: AppColors.well,
        interactionOptions: InteractionOptions(
          flags: widget.interactive ? InteractiveFlag.all & ~InteractiveFlag.rotate : InteractiveFlag.none,
        ),
        onMapReady: () => _ready = true,
        onPositionChanged: (_, byHand) {
          if (!byHand || _moved) return;
          _glide.stop();
          setState(() => _moved = true);
        },
      ),
      children: [
        BaseMap.tiles(packageName: 'in.yathri.yathri'),
        if (route.length >= 2)
          PolylineLayer(polylines: [
            Polyline(
              points: route,
              strokeWidth: 5,
              color: AppColors.accent,
              borderStrokeWidth: 2,
              borderColor: AppColors.surface,
              strokeCap: StrokeCap.round,
              strokeJoin: StrokeJoin.round,
            ),
          ]),
        MarkerLayer(markers: [
          if (route.isNotEmpty) Marker(point: route.first, width: 18, height: 18, child: const _Dot(AppColors.gold)),
          if (route.length >= 2 && live == null)
            Marker(point: route.last, width: 18, height: 18, child: const _Dot(AppColors.accent)),
          if (live != null) Marker(point: live, width: 40, height: 40, child: const _LiveDot()),
        ]),
        Padding(
          padding: EdgeInsets.only(bottom: widget.interactive ? widget.padding.bottom - 40 : 0),
          child: const MapAttribution(),
        ),
      ],
    );
    // A map that only shows something must not take the keyboard's focus.
    if (!widget.interactive) return ExcludeFocus(child: map);
    return Stack(children: [
      map,
      Positioned(
        right: Gaps.l,
        bottom: widget.padding.bottom - 40 + Gaps.xxl,
        child: IgnorePointer(
          ignoring: !_moved,
          child: AnimatedOpacity(
            opacity: _moved ? 1 : 0,
            duration: Motion.quick,
            child: MapButton(
              icon: live == null ? Icons.zoom_out_map_rounded : Icons.my_location_rounded,
              tooltip: live == null ? 'Show the whole route' : 'Follow my trip',
              onPressed: _reset,
            ),
          ),
        ),
      ),
    ]);
  }
}

/// A round button that sits on a map.
class MapButton extends StatelessWidget {
  const MapButton({super.key, required this.icon, required this.tooltip, required this.onPressed});
  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => IconButton(
        tooltip: tooltip,
        onPressed: onPressed,
        icon: Icon(icon, size: 22),
        style: IconButton.styleFrom(
          backgroundColor: AppColors.surface,
          foregroundColor: AppColors.ink,
          fixedSize: const Size.square(44),
          side: const BorderSide(color: AppColors.line),
        ),
      );
}

class _Dot extends StatelessWidget {
  const _Dot(this.color);
  final Color color;

  @override
  Widget build(BuildContext context) => DecoratedBox(
        decoration: BoxDecoration(
          color: color,
          shape: BoxShape.circle,
          border: Border.all(color: AppColors.surface, width: 3),
        ),
      );
}

class _LiveDot extends StatefulWidget {
  const _LiveDot();

  @override
  State<_LiveDot> createState() => _LiveDotState();
}

class _LiveDotState extends State<_LiveDot> with SingleTickerProviderStateMixin {
  late final _pulse = AnimationController(vsync: this, duration: const Duration(milliseconds: 1800));
  late final _grow = CurvedAnimation(parent: _pulse, curve: Curves.easeOut);
  late final _fade = Tween(begin: 0.3, end: 0.0).animate(_grow);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _pulse.stop();
    } else if (!_pulse.isAnimating) {
      _pulse.repeat();
    }
  }

  @override
  void dispose() {
    _grow.dispose();
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
        child: Stack(alignment: Alignment.center, children: [
          FadeTransition(
            opacity: _fade,
            child: ScaleTransition(
              scale: _grow,
              child: const DecoratedBox(
                decoration: BoxDecoration(color: AppColors.accent, shape: BoxShape.circle),
                child: SizedBox.expand(),
              ),
            ),
          ),
          const SizedBox.square(dimension: 20, child: _Dot(AppColors.accent)),
        ]),
      );
}
