import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../../core/utils/india_time.dart';
import '../../domain/traffic_filter.dart';
import '../../providers/admin_providers.dart';
import '../portal_theme.dart';

/// Date, day and time-of-day filters. They apply to every page.
class TrafficFilterBar extends ConsumerWidget {
  const TrafficFilterBar({super.key});

  Future<void> _pickDates(BuildContext context, WidgetRef ref) async {
    final notifier = ref.read(trafficFilterProvider.notifier);
    final filter = ref.read(trafficFilterProvider);
    final now = IndiaTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final from = filter.customFrom;
    final to = filter.customTo;
    final range = await showDateRangePicker(
      context: context,
      firstDate: DateTime(today.year - 2),
      lastDate: today,
      initialEntryMode: MediaQuery.sizeOf(context).width >= 720
          ? DatePickerEntryMode.input
          : DatePickerEntryMode.calendar,
      initialDateRange: from != null && to != null ? DateTimeRange(start: from, end: to) : null,
      helpText: 'Choose dates',
      builder: (context, dialog) => Localizations.override(
        context: context,
        delegates: const [_IndianDatesDelegate()],
        child: dialog,
      ),
    );
    if (range != null) notifier.setCustomDates(range.start, range.end);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final filter = ref.watch(trafficFilterProvider);
    final notifier = ref.read(trafficFilterProvider.notifier);
    final d = DateFormat('d MMM');

    String windowLabel(DateWindow w) =>
        w == DateWindow.custom && filter.window == w && filter.customFrom != null
            ? '${d.format(filter.customFrom!)} – ${d.format(filter.customTo!)}'
            : w.label;

    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(
        color: PortalColors.surface,
        border: Border(bottom: BorderSide(color: PortalColors.line)),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Row(children: [
          _Group(
            label: 'Dates',
            children: [
              for (final w in DateWindow.values)
                _Option(
                  label: windowLabel(w),
                  selected: filter.window == w,
                  onTap: () => w == DateWindow.custom ? _pickDates(context, ref) : notifier.setWindow(w),
                ),
            ],
          ),
          const SizedBox(width: 16),
          _Group(
            label: 'Days',
            children: [
              for (final k in DayKind.values)
                _Option(
                  label: k.label,
                  selected: filter.dayKind == k,
                  onTap: () => notifier.setDayKind(k),
                ),
            ],
          ),
          const SizedBox(width: 16),
          _Group(
            label: 'Time',
            children: [
              for (final p in DayPart.values)
                _Option(
                  label: p.label,
                  tooltip: p.hours,
                  selected: filter.hour == null && filter.dayPart == p,
                  onTap: () => notifier.setDayPart(p),
                ),
            ],
          ),
        ]),
      ),
    );
  }
}

class _Group extends StatelessWidget {
  const _Group({required this.label, required this.children});
  final String label;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Row(children: [
        Text(label, style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(width: 8),
        DecoratedBox(
          decoration: BoxDecoration(
            border: Border.all(color: PortalColors.line),
            borderRadius: BorderRadius.circular(4),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: Row(children: [
              for (var i = 0; i < children.length; i++) ...[
                if (i > 0) const SizedBox(height: 32, child: VerticalDivider(width: 1)),
                children[i],
              ],
            ]),
          ),
        ),
      ]);
}

class _Option extends StatelessWidget {
  const _Option({required this.label, required this.selected, required this.onTap, this.tooltip});
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final option = Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? PortalColors.accent : PortalColors.surface,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 32),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
              child: Text(
                label,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: selected ? Colors.white : PortalColors.ink,
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                      height: 1.25,
                    ),
              ),
            ),
          ),
        ),
      ),
    );
    final tip = tooltip;
    return tip == null ? option : Tooltip(message: tip, child: option);
  }
}

/// Typed dates read day/month/year, as they are written in India. Flutter's
/// built-in English text expects the American order.
class _IndianDates extends DefaultMaterialLocalizations {
  const _IndianDates();

  static final _format = DateFormat('dd/MM/yyyy');

  @override
  String get dateHelpText => 'dd/mm/yyyy';

  @override
  String formatCompactDate(DateTime date) => _format.format(date);

  @override
  DateTime? parseCompactDate(String? inputString) {
    if (inputString == null) return null;
    try {
      return _format.parseStrict(inputString.trim());
    } on FormatException {
      return null;
    }
  }
}

class _IndianDatesDelegate extends LocalizationsDelegate<MaterialLocalizations> {
  const _IndianDatesDelegate();

  @override
  bool isSupported(Locale locale) => true;

  @override
  Future<MaterialLocalizations> load(Locale locale) => SynchronousFuture(const _IndianDates());

  @override
  bool shouldReload(_IndianDatesDelegate old) => false;
}
