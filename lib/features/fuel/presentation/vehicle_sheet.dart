import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/widgets/sheet.dart';
import '../providers/fuel_providers.dart';
import 'vehicle_form.dart';

/// Edit vehicle type, mileage, fuel price and service interval. These make
/// fuel cost and the service reminder match the user's own vehicle.
Future<void> showVehicleSheet(BuildContext context, WidgetRef ref) async {
  final notifier = ref.read(fuelProfileProvider.notifier);
  var edited = ref.read(fuelProfileValueProvider);

  final save = await showAppSheet<bool>(
    context,
    title: 'Your vehicle',
    builder: (_) => VehicleForm(initial: edited, showService: true, onChanged: (p) => edited = p),
    actions: (context) => [
      FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Save')),
    ],
  );
  if (save == true) await notifier.save(edited);
}
