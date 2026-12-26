import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../portal_theme.dart';

@immutable
class HeatPoint {
  const HeatPoint(this.position, this.intensity);
  final LatLng position;

  /// 0..1 relative to the busiest point on the map.
  final double intensity;
}

/// Soft circles whose colour and opacity rise with traffic. Overlapping
/// circles build up, so busy areas glow without any road being traced.
class HeatLayer extends StatelessWidget {
  const HeatLayer({
    super.key,
    required this.points,
    required this.radiusMeters,
    this.minRadius = 14,
    this.maxRadius = 90,
    this.opacity = 1,
  });

  final List<HeatPoint> points;
  final double radiusMeters;

  /// Limits in screen pixels, so circles stay visible when zoomed out and
  /// never swallow the map when zoomed in.
  final double minRadius;
  final double maxRadius;
  final double opacity;

  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: RepaintBoundary(
          child: CustomPaint(
            size: Size.infinite,
            painter: _HeatPainter(
              camera: MapCamera.of(context),
              points: points,
              radiusMeters: radiusMeters,
              minRadius: minRadius,
              maxRadius: maxRadius,
              opacity: opacity,
            ),
          ),
        ),
      );
}

class _HeatPainter extends CustomPainter {
  _HeatPainter({
    required this.camera,
    required this.points,
    required this.radiusMeters,
    required this.minRadius,
    required this.maxRadius,
    required this.opacity,
  });

  final MapCamera camera;
  final List<HeatPoint> points;
  final double radiusMeters;
  final double minRadius;
  final double maxRadius;
  final double opacity;

  @override
  void paint(Canvas canvas, Size size) {
    if (points.isEmpty || opacity <= 0) return;
    final latitude = camera.center.latitude * math.pi / 180;
    final metresPerPixel = 156543.03392 * math.cos(latitude) / math.pow(2, camera.zoom);
    final base = (radiusMeters / metresPerPixel).clamp(minRadius, maxRadius);

    // Quietest first, so the busiest areas end up on top.
    for (final p in points.reversed) {
      final centre = camera.latLngToScreenOffset(p.position);
      final radius = base * (0.8 + 0.7 * p.intensity);
      if (centre.dx < -radius ||
          centre.dy < -radius ||
          centre.dx > size.width + radius ||
          centre.dy > size.height + radius) {
        continue;
      }
      final colour = PortalColors.density(p.intensity);
      final alpha = (0.32 + 0.5 * p.intensity) * opacity;
      final rect = Rect.fromCircle(center: centre, radius: radius);
      canvas.drawCircle(
        centre,
        radius,
        Paint()
          ..shader = RadialGradient(
            colors: [
              colour.withValues(alpha: alpha),
              colour.withValues(alpha: alpha * 0.55),
              colour.withValues(alpha: 0),
            ],
            stops: const [0, 0.45, 1],
          ).createShader(rect),
      );
    }
  }

  @override
  bool shouldRepaint(_HeatPainter old) =>
      old.camera != camera || old.points != points || old.opacity != opacity;
}
