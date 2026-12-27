import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';

/// The background map used everywhere. Kept in one place so the tile provider
/// can be changed at build time:
///
///   flutter build web --dart-define=YATHRI_TILE_URL=https://…/{z}/{x}/{y}.png
///
/// The default is OpenStreetMap's own server, which is fine for development
/// and small audiences. A public launch should use a hosted tile provider.
abstract final class BaseMap {
  static const _url = String.fromEnvironment(
    'YATHRI_TILE_URL',
    defaultValue: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
  );

  /// Off in widget tests, which must not reach for the network.
  @visibleForTesting
  static bool online = true;

  static Widget tiles({required String packageName}) => !online
      ? const SizedBox.shrink()
      : TileLayer(
          urlTemplate: _url,
          userAgentPackageName: packageName,
          maxNativeZoom: 19,
          tileDisplay: const TileDisplay.fadeIn(duration: Duration(milliseconds: 180)),
        );

  /// Greyed-out tiles, so data drawn on top is the only colour on the map.
  static Widget mutedTiles({required String packageName}) => !online
      ? const SizedBox.shrink()
      : ColorFiltered(
          // Luminance only, lifted towards a cool white.
          colorFilter: const ColorFilter.matrix(<double>[
            0.10, 0.33, 0.03, 0, 131, //
            0.10, 0.33, 0.03, 0, 132, //
            0.10, 0.33, 0.03, 0, 135, //
            0, 0, 0, 1, 0, //
          ]),
          child: tiles(packageName: packageName),
        );
}

/// Credit required by the OpenStreetMap licence on every map.
class MapAttribution extends StatelessWidget {
  const MapAttribution({super.key, this.alignment = Alignment.bottomRight});
  final Alignment alignment;

  @override
  Widget build(BuildContext context) => Align(
        alignment: alignment,
        child: IgnorePointer(
          child: Container(
            margin: const EdgeInsets.all(4),
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.82),
              borderRadius: BorderRadius.circular(3),
            ),
            child: const Text(
              '© OpenStreetMap contributors',
              textScaler: TextScaler.noScaling,
              style: TextStyle(fontSize: 10, height: 1.2, color: Color(0xFF3C4639)),
            ),
          ),
        ),
      );
}
