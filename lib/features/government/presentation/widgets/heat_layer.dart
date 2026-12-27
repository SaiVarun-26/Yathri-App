import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart' show LatLng;

import '../../domain/mobility_analytics.dart';
import '../../domain/region.dart';
import '../portal_theme.dart';
import 'area_paths.dart';

/// Trip density over an area, worked out as one continuous surface.
///
/// Each cell spreads over its surroundings as a Gaussian. The spreads are
/// added up first and only the sum is coloured, so neighbouring cells melt
/// into each other and none shows as a shape of its own. Colour and opacity
/// both follow the sum, and quiet places stay clear.
@immutable
class DensityField {
  const DensityField({
    required this.west,
    required this.north,
    required this.step,
    required this.width,
    required this.height,
    required this.pixels,
  });

  /// The top left corner and the size of a pixel, in [Mercator] degrees, so
  /// the picture lines up with the map at any zoom.
  final double west;
  final double north;
  final double step;
  final int width;
  final int height;

  /// Premultiplied RGBA.
  final Uint8List pixels;

  static const _reach = 3.2;

  /// [spread] is the Gaussian's standard deviation in metres. [strength] is
  /// how strong the densest place gets, 0 to 1. Null without any cells.
  static DensityField? of(List<HeatCell> cells, {required double spread, required double strength}) {
    if (cells.isEmpty) return null;
    var (west, east, south, north) = (180.0, -180.0, 90.0, -90.0);
    for (final HeatCell(:zone) in cells) {
      west = math.min(west, zone.centerLng);
      east = math.max(east, zone.centerLng);
      south = math.min(south, zone.centerLat);
      north = math.max(north, zone.centerLat);
    }
    final sigma = spread / (111320 * math.cos((south + north) / 2 * math.pi / 180));
    final margin = sigma * _reach;
    west -= margin;
    final top = Mercator.fromLat(north) + margin;
    final spanX = east + margin - west;
    final spanY = top - Mercator.fromLat(south) + margin;
    final step = math.max(sigma / 4, math.max(spanX, spanY) / 640);
    final width = (spanX / step).ceil() + 1;
    final height = (spanY / step).ceil() + 1;

    final sum = Float64List(width * height);
    final reach = (margin / step).ceil();
    final fall = -0.5 * (step / sigma) * (step / sigma);
    final across = Float64List(reach * 2 + 1);
    for (final HeatCell(:zone, :weight) in cells) {
      final cx = (zone.centerLng - west) / step;
      final cy = (top - Mercator.fromLat(zone.centerLat)) / step;
      final left = cx.round() - reach;
      for (var i = 0; i < across.length; i++) {
        final d = left + i - cx;
        across[i] = math.exp(fall * d * d);
      }
      for (var y = math.max(0, cy.round() - reach); y <= math.min(height - 1, cy.round() + reach); y++) {
        final down = weight * math.exp(fall * (y - cy) * (y - cy));
        for (var i = math.max(0, -left); i < across.length && left + i < width; i++) {
          sum[y * width + left + i] += down * across[i];
        }
      }
    }

    var most = 0.0;
    for (final v in sum) {
      if (v > most) most = v;
    }
    final colours = _colours();
    final pixels = Uint8List(width * height * 4);
    for (var i = 0; i < sum.length; i++) {
      // The square root, or the busiest city would leave every other one blank.
      final c = colours[(math.sqrt(sum[i] / most * strength) * 255).round().clamp(0, 255)];
      pixels[i * 4] = c >> 16 & 255;
      pixels[i * 4 + 1] = c >> 8 & 255;
      pixels[i * 4 + 2] = c & 255;
      pixels[i * 4 + 3] = c >> 24 & 255;
    }
    return DensityField(west: west, north: top, step: step, width: width, height: height, pixels: pixels);
  }

  /// Premultiplied ARGB for 256 densities: clear, then green to red.
  static Uint32List _colours() {
    final out = Uint32List(256);
    for (var i = 0; i < 256; i++) {
      final t = i / 255;
      final a = opacity(t);
      final c = PortalColors.density((t - 0.18) / 0.82);
      int part(double v) => (v * a * 255).round();
      out[i] = (a * 255).round() << 24 | part(c.r) << 16 | part(c.g) << 8 | part(c.b);
    }
    return out;
  }

  /// How solid a density is drawn, from nothing to most of the way.
  static double opacity(double t) {
    final x = ((t - 0.06) / 0.5).clamp(0.0, 1.0);
    return x * x * (3 - 2 * x) * 0.78;
  }
}

/// Draws a [DensityField] on the map. A new one, for another hour, area or
/// zoom, fades in over the last.
class HeatLayer extends StatefulWidget {
  const HeatLayer({
    super.key,
    required this.cells,
    required this.cellKm,
    required this.most,
    required this.paths,
    required this.inside,
  });
  final List<HeatCell> cells;

  /// How wide each of [cells] is.
  final int cellKm;

  /// Trips the strongest colour stands for. When the busiest cell has fewer,
  /// as in a quiet hour, the whole surface is fainter.
  final int most;

  /// The surface stays inside this area, or the region when it is null.
  final Area? inside;
  final AreaPaths paths;

  @override
  State<HeatLayer> createState() => _HeatLayerState();
}

typedef _Picture = ({ui.Image image, DensityField field});

class _HeatLayerState extends State<HeatLayer> with SingleTickerProviderStateMixin {
  late final AnimationController _fade = AnimationController(vsync: this, value: 1);
  _Picture? _now;
  _Picture? _before;
  int? _zoom;
  int _asked = 0;

  @override
  void didUpdateWidget(HeatLayer old) {
    super.didUpdateWidget(old);
    if (!listEquals(old.cells, widget.cells) || old.most != widget.most) _zoom = null;
  }

  @override
  void dispose() {
    _asked = -1;
    _fade.dispose();
    _now?.image.dispose();
    _before?.image.dispose();
    super.dispose();
  }

  Future<void> _draw(MapCamera camera, int zoom) async {
    final asked = ++_asked;
    await null; // Not while the map is still being built.
    final metresPerPixel =
        156543.03392 * math.cos(camera.center.latitude * math.pi / 180) / math.pow(2, zoom / 2);
    final field = DensityField.of(
      widget.cells,
      // Never narrower than the cells themselves, or each would stand alone.
      spread: math.max(1100.0 * widget.cellKm, 14 * metresPerPixel),
      strength: widget.cells.isEmpty ? 0 : math.min(1, widget.cells.first.weight / math.max(1, widget.most)),
    );
    _Picture? next;
    if (field != null) {
      final done = Completer<ui.Image>();
      ui.decodeImageFromPixels(field.pixels, field.width, field.height, ui.PixelFormat.rgba8888, done.complete);
      next = (image: await done.future, field: field);
    }
    if (asked != _asked || !mounted) {
      next?.image.dispose();
      return;
    }
    setState(() {
      _before?.image.dispose();
      _before = _now;
      _now = next;
    });
    _fade.duration = Motion.of(context, const Duration(milliseconds: 320));
    unawaited(_fade.forward(from: 0));
  }

  @override
  Widget build(BuildContext context) {
    final camera = MapCamera.of(context);
    // The surface sharpens every half step of zoom, not on every frame.
    final zoom = (camera.zoom * 2).round();
    if (zoom != _zoom) {
      _zoom = zoom;
      unawaited(_draw(camera, zoom));
    }
    return IgnorePointer(
      child: RepaintBoundary(
        child: CustomPaint(
          size: Size.infinite,
          painter: _HeatPainter(camera, widget.paths, widget.inside, _now, _before, _fade),
        ),
      ),
    );
  }
}

class _HeatPainter extends CustomPainter {
  _HeatPainter(this.camera, this.paths, this.inside, this.now, this.before, this.fade) : super(repaint: fade);
  final MapCamera camera;
  final AreaPaths paths;
  final Area? inside;
  final _Picture? now;
  final _Picture? before;
  final Animation<double> fade;

  @override
  void paint(Canvas canvas, Size size) {
    if (now == null && (before == null || fade.value == 1)) return;
    canvas.save();
    paths.clip(canvas, camera, inside);
    final t = Curves.easeInOut.transform(fade.value);
    if (t < 1) _paint(canvas, before, 1 - t);
    _paint(canvas, now, t);
    canvas.restore();
  }

  void _paint(Canvas canvas, _Picture? picture, double opacity) {
    if (picture == null || opacity <= 0) return;
    final (:image, :field) = picture;
    // A pixel's value belongs to its centre.
    final half = field.step / 2;
    LatLng at(double x, double y) =>
        LatLng(Mercator.toLat(field.north - y * field.step + half), field.west + x * field.step - half);
    canvas.drawImageRect(
      image,
      Offset.zero & Size(field.width.toDouble(), field.height.toDouble()),
      Rect.fromPoints(
        camera.latLngToScreenOffset(at(0, 0)),
        camera.latLngToScreenOffset(at(field.width.toDouble(), field.height.toDouble())),
      ),
      Paint()
        ..filterQuality = FilterQuality.high
        ..color = Color.fromRGBO(255, 255, 255, opacity),
    );
  }

  @override
  bool shouldRepaint(_HeatPainter old) =>
      old.camera != camera || old.now != now || old.before != before || old.inside != inside;
}
