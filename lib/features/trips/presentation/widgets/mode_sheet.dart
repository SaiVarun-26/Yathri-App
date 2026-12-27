import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/sheet.dart';
import '../../domain/transport_mode.dart';
import '../../domain/trip.dart';
import '../../providers/trip_providers.dart';
import '../mode_visuals.dart';

/// Lets the person say how they really travelled.
Future<void> showModeSheet(BuildContext context, WidgetRef ref, Trip trip) async {
  final trips = ref.read(tripsProvider.notifier);
  final chosen = await showAppSheet<TransportMode>(
    context,
    title: 'How did you travel?',
    message: 'FlowAtlas learns from your answer and recognises similar trips better next time.',
    builder: (context) => Wrap(spacing: Gaps.s, runSpacing: Gaps.s, children: [
      for (final mode in TransportMode.values)
        if (mode != TransportMode.unknown)
          ChoiceChip(
            avatar: Icon(mode.icon, size: 18, color: mode == trip.mode ? AppColors.accent : AppColors.muted),
            label: Text(mode.label),
            selected: mode == trip.mode,
            onSelected: (_) => Navigator.pop(context, mode),
          ),
    ]),
  );
  if (chosen == null) return;
  HapticFeedback.selectionClick();
  await trips.correctMode(trip, chosen);
}
