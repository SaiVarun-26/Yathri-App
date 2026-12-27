import 'package:flutter/material.dart';

/// The picture on each achievement's medal, by the achievement's id.
IconData badgeIcon(String id) => switch (id) {
      'green' => Icons.eco_outlined,
      'explorer' => Icons.explore_outlined,
      'walker' => Icons.directions_walk_rounded,
      'cyclist' => Icons.directions_bike_rounded,
      'tourism' => Icons.landscape_outlined,
      'regular' => Icons.route_rounded,
      'streak' => Icons.calendar_month_outlined,
      _ => Icons.workspace_premium_outlined,
    };
