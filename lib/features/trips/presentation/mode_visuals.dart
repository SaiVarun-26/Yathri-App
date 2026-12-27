import 'package:flutter/material.dart';

import '../domain/transport_mode.dart';

extension TransportModeVisuals on TransportMode {
  IconData get icon => switch (this) {
        TransportMode.walking => Icons.directions_walk_rounded,
        TransportMode.running => Icons.directions_run_rounded,
        TransportMode.cycling => Icons.directions_bike_rounded,
        TransportMode.bike => Icons.two_wheeler_rounded,
        TransportMode.car => Icons.directions_car_rounded,
        TransportMode.bus => Icons.directions_bus_rounded,
        TransportMode.metro => Icons.subway_rounded,
        TransportMode.train => Icons.train_rounded,
        TransportMode.auto => Icons.electric_rickshaw_rounded,
        TransportMode.taxi => Icons.local_taxi_rounded,
        TransportMode.unknown => Icons.route_rounded,
      };
}
