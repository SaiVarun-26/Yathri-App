import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart' show LatLng;

import '../../domain/region.dart';

/// The map's own projection, in degrees: longitudes stay as they are and
/// latitudes stretch towards the poles.
abstract final class Mercator {
  static double fromLat(double lat) => math.log(math.tan(math.pi / 4 + lat * math.pi / 360)) * 180 / math.pi;
  static double toLat(double y) => (math.atan(math.exp(y * math.pi / 180)) * 2 - math.pi / 2) * 180 / math.pi;
}

/// A region's boundaries, made once. After that they are only moved and
/// scaled with the map, so panning takes no longer with thousands of points.
class AreaPaths {
  AreaPaths(this._region);
  final Region _region;

  /// Paths are measured from here, in [Mercator] degrees.
  late final _origin = LatLng(_region.config.bounds.north, _region.config.bounds.west);
  late final _top = Mercator.fromLat(_origin.latitude);

  final _areas = <Area, Path>{};
  final _outsides = <Area?, Path>{};
  late final Path _whole = _region.childrenOf(null).fold(Path(), (all, a) => all..addPath(of(a), Offset.zero));

  Offset _at(double lat, double lng) => Offset(lng - _origin.longitude, _top - Mercator.fromLat(lat));

  /// Whether a place is inside [path], which is one of those below.
  @visibleForTesting
  bool contains(Path path, double lat, double lng) => path.contains(_at(lat, lng));

  /// One area, or the whole region when that is null.
  Path of(Area? area) => area == null
      ? _whole
      : _areas.putIfAbsent(area, () {
          final path = Path();
          for (final ring in area.rings) {
            path.addPolygon([for (final (lat, lng) in ring) _at(lat, lng)], true);
          }
          return path;
        });

  /// Everything but [area], far beyond every edge of the screen.
  Path outside(Area? area) => _outsides.putIfAbsent(
        area,
        () => Path()
          ..fillType = PathFillType.evenOdd
          ..addRect(const Rect.fromLTRB(-90, -90, 90, 90))
          ..addPath(of(area), Offset.zero),
      );

  /// Runs [draw] with the canvas lined up with the paths. It is given the
  /// width of a pixel at this zoom, to draw lines with.
  void paint(Canvas canvas, MapCamera camera, void Function(double pixel) draw) {
    final (at, scale) = _place(camera);
    canvas
      ..save()
      ..translate(at.dx, at.dy)
      ..scale(scale);
    draw(1 / scale);
    canvas.restore();
  }

  /// Keeps what is drawn next inside [area].
  void clip(Canvas canvas, MapCamera camera, Area? area) {
    final (at, scale) = _place(camera);
    canvas
      ..translate(at.dx, at.dy)
      ..scale(scale)
      ..clipPath(of(area))
      ..scale(1 / scale)
      ..translate(-at.dx, -at.dy);
  }

  (Offset, double) _place(MapCamera camera) =>
      (camera.latLngToScreenOffset(_origin), 256 * math.pow(2, camera.zoom) / 360);
}

/// Draws with a region's [AreaPaths] on the map.
class AreaLayer extends StatelessWidget {
  const AreaLayer({super.key, required this.paths, required this.shows, required this.draw});
  final AreaPaths paths;

  /// Everything the drawing depends on besides the camera. Drawn again when
  /// it changes.
  final Object shows;
  final void Function(Canvas canvas, double pixel) draw;

  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: CustomPaint(size: Size.infinite, painter: _AreaPainter(paths, MapCamera.of(context), shows, draw)),
      );
}

class _AreaPainter extends CustomPainter {
  const _AreaPainter(this.paths, this.camera, this.shows, this.draw);
  final AreaPaths paths;
  final MapCamera camera;
  final Object shows;
  final void Function(Canvas canvas, double pixel) draw;

  @override
  void paint(Canvas canvas, Size size) => paths.paint(canvas, camera, (pixel) => draw(canvas, pixel));

  @override
  bool shouldRepaint(_AreaPainter old) => old.camera != camera || old.shows != shows;
}
