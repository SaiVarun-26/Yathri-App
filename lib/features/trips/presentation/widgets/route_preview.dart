import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../domain/track_point.dart';

/// The shape of a route as a line. No map tiles, so it is instant, works
/// offline and costs little in a long list.
class RouteShape extends StatelessWidget {
  const RouteShape({
    super.key,
    required this.route,
    this.color = AppColors.accent,
    this.startColor = AppColors.gold,
    this.strokeWidth = 2.2,
    this.padding = 9,
  });

  final List<TrackPoint> route;
  final Color color;
  final Color startColor;
  final double strokeWidth;
  final double padding;

  static bool canDraw(List<TrackPoint> route) => route.length >= 2;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size.infinite, painter: _RoutePainter(route, color, startColor, strokeWidth, padding));
}

/// The route on a small square, for a list of trips.
class RoutePreview extends StatelessWidget {
  const RoutePreview({super.key, required this.route, required this.fallback, this.size = 48});
  final List<TrackPoint> route;

  /// Shown when the route is not on this phone.
  final IconData fallback;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(color: AppColors.well, borderRadius: BorderRadius.circular(Gaps.radiusSmall)),
        child: RouteShape.canDraw(route)
            ? RouteShape(route: route)
            : Icon(fallback, size: size * 0.48, color: AppColors.muted),
      );
}

class _RoutePainter extends CustomPainter {
  _RoutePainter(this.route, this.color, this.startColor, this.strokeWidth, this.padding);

  final List<TrackPoint> route;
  final Color color;
  final Color startColor;
  final double strokeWidth;
  final double padding;

  /// At most about 60 points: the shape survives and the cost stays small.
  static List<TrackPoint> _thin(List<TrackPoint> route) {
    if (route.length <= 60) return route;
    final step = route.length / 60;
    return [for (var i = 0; i < 60; i++) route[(i * step).floor()], route.last];
  }

  @override
  void paint(Canvas canvas, Size size) {
    final points = _thin(route);
    var minLat = double.infinity, maxLat = -double.infinity;
    var minLng = double.infinity, maxLng = -double.infinity;
    for (final p in points) {
      minLat = math.min(minLat, p.lat);
      maxLat = math.max(maxLat, p.lat);
      minLng = math.min(minLng, p.lng);
      maxLng = math.max(maxLng, p.lng);
    }
    // Longitude degrees shrink with latitude; keep the shape undistorted.
    final lngScale = math.cos(points.first.lat * math.pi / 180);
    final spanX = math.max((maxLng - minLng) * lngScale, 1e-6);
    final spanY = math.max(maxLat - minLat, 1e-6);
    final scale = math.min((size.width - padding * 2) / spanX, (size.height - padding * 2) / spanY);
    final offsetX = (size.width - spanX * scale) / 2;
    final offsetY = (size.height - spanY * scale) / 2;

    Offset at(TrackPoint p) => Offset(
          offsetX + (p.lng - minLng) * lngScale * scale,
          size.height - offsetY - (p.lat - minLat) * scale,
        );

    final start = at(points.first);
    final path = Path()..moveTo(start.dx, start.dy);
    for (final p in points.skip(1)) {
      final o = at(p);
      path.lineTo(o.dx, o.dy);
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
    canvas
      ..drawCircle(start, strokeWidth * 1.35, Paint()..color = startColor)
      ..drawCircle(at(points.last), strokeWidth * 1.35, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_RoutePainter old) =>
      !identical(old.route, route) || old.color != color || old.strokeWidth != strokeWidth;
}
