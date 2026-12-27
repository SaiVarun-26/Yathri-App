import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/common_widgets.dart';
import '../../../core/widgets/panel.dart';
import '../../../core/widgets/sheet.dart';
import '../../analytics/providers/analytics_providers.dart';
import '../domain/fuel_profile.dart';
import '../providers/fuel_providers.dart';
import 'vehicle_sheet.dart';

/// Fuel cost for every period, and exactly how the number is worked out.
class FuelCostCard extends ConsumerWidget {
  const FuelCostCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    final fuel = ref.watch(fuelSummaryProvider);
    final profile = ref.watch(fuelProfileValueProvider);

    if (profile.vehicleType == VehicleType.none) {
      return PanelList(children: [
        const PanelRow(
          title: 'No fuel cost',
          subtitle: 'You said you have no vehicle, so only bus, auto and taxi fares are counted.',
        ),
        PanelRow(title: 'Add a vehicle', onTap: () => showVehicleSheet(context, ref)),
      ]);
    }

    final trend = fuel.monthTrend;
    return PanelList(children: [
      Padding(
        padding: const EdgeInsets.all(Gaps.l),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          FigureGrid(columns: 3, figures: [
            (Fmt.rupees(fuel.today.costInr), 'Today'),
            (Fmt.rupees(fuel.week.costInr), 'This week'),
            (Fmt.rupees(fuel.month.costInr), 'This month'),
            (Fmt.rupees(fuel.year.costInr), 'This year'),
            (Fmt.rupees(fuel.allTime.costInr), 'Since you started'),
            ('${fuel.month.amount.toStringAsFixed(1)} ${profile.fuelUnit}', 'Used this month'),
          ]),
          if (trend != null) ...[const SizedBox(height: Gaps.l), Text(_trendText(trend), style: text.bodyMedium)],
          if (fuel.monthFaresInr >= 1) ...[
            const SizedBox(height: Gaps.s),
            Text(
              'Plus about ${Fmt.rupees(fuel.monthFaresInr)} in bus, auto and taxi fares this month.',
              style: text.bodySmall,
            ),
          ],
        ]),
      ),
      PanelRow(title: 'How this is worked out', onTap: () => _explain(context, ref)),
    ]);
  }

  Future<void> _explain(BuildContext context, WidgetRef ref) async {
    final change = await showAppSheet<bool>(
      context,
      title: 'How fuel cost is worked out',
      builder: (_) => _HowItWorks(profile: ref.read(fuelProfileValueProvider), fuel: ref.read(fuelSummaryProvider)),
      actions: (context) => [
        OutlinedButton(onPressed: () => Navigator.pop(context, true), child: const Text('Change vehicle or price')),
      ],
    );
    if (change == true && context.mounted) await showVehicleSheet(context, ref);
  }
}

String _trendText(double trend) {
  final pct = (trend.abs() * 100).round();
  if (pct < 5) return 'About the same as the same days last month.';
  return trend > 0
      ? 'You have spent $pct% more on fuel than the same days last month.'
      : 'You have spent $pct% less on fuel than the same days last month.';
}

class _HowItWorks extends StatelessWidget {
  const _HowItWorks({required this.profile, required this.fuel});
  final FuelProfile profile;
  final FuelSummary fuel;

  static String _n(double v) => v == v.roundToDouble() ? v.round().toString() : v.toStringAsFixed(1);

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final month = fuel.month;
    final unit = profile.fuelType.mileageUnit;
    final vehicles = [
      if (profile.vehicleType.hasBike) 'bike ${_n(profile.bikeKmpl)} $unit',
      if (profile.vehicleType.hasCar) 'car ${_n(profile.carKmpl)} $unit',
    ].join(', ');
    final fuelName =
        profile.fuelType == FuelType.electric ? 'electricity' : profile.fuelType.label.toLowerCase();
    final quiet = text.bodyMedium?.copyWith(color: AppColors.muted);

    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('Fuel used = distance ÷ mileage', style: text.titleMedium),
      const SizedBox(height: Gaps.xs),
      Text('Fuel cost = fuel used × price', style: text.titleMedium),
      const SizedBox(height: Gaps.l),
      Text(
        'Your figures: $vehicles, $fuelName ₹${_n(profile.pricePerLitre)} a ${profile.fuelType.unitName}'
        '${profile.configured ? '' : ' (typical values, until you enter yours)'}.',
        style: quiet,
      ),
      const SizedBox(height: Gaps.m),
      Text(
        month.km > 0
            ? 'This month: ${month.km.toStringAsFixed(month.km < 10 ? 1 : 0)} km ÷ mileage = '
                '${month.amount.toStringAsFixed(1)} ${profile.fuelUnit}, '
                '× ₹${_n(profile.pricePerLitre)} = ${Fmt.rupees(month.costInr)}.'
            : 'Once you travel by car or bike, a worked example for your month appears here.',
        style: quiet,
      ),
      const SizedBox(height: Gaps.m),
      Text(
        'Only car and bike trips use fuel. The same price is used for all past trips, so changing it updates every total.',
        style: quiet,
      ),
    ]);
  }
}
