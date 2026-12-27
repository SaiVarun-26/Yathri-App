import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../domain/traffic_filter.dart';
import '../../providers/admin_providers.dart';
import '../portal_theme.dart';
import 'portal_widgets.dart';

/// Date, day and time-of-day filters. They apply to every page.
class TrafficFilterBar extends ConsumerWidget {
  const TrafficFilterBar({super.key, this.floating = false});

  /// Over the map, without a strip of its own.
  final bool floating;

  Future<void> _pickDates(BuildContext context, WidgetRef ref) async {
    final notifier = ref.read(trafficFilterProvider.notifier);
    final filter = ref.read(trafficFilterProvider);
    final now = ref.read(regionProvider).config.clock.now();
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
        delegates: const [_DayFirstDatesDelegate()],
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

    final filters = SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: floating
          ? EdgeInsets.zero
          : EdgeInsets.symmetric(
              horizontal: MediaQuery.sizeOf(context).width < 720 ? Gap.x2 : Gap.x3,
              vertical: Gap.x1,
            ),
      child: Row(children: [
        _Group(
          label: 'Dates',
          children: [
            for (final w in DateWindow.values)
              PortalSegment(
                label: windowLabel(w),
                selected: filter.window == w,
                onTap: () => w == DateWindow.custom ? _pickDates(context, ref) : notifier.setWindow(w),
              ),
          ],
        ),
        SizedBox(width: floating ? Gap.x1 : Gap.x2),
        _Group(
          label: 'Days',
          children: [
            for (final k in DayKind.values)
              PortalSegment(
                label: k.label,
                selected: filter.dayKind == k,
                onTap: () => notifier.setDayKind(k),
              ),
          ],
        ),
        SizedBox(width: floating ? Gap.x1 : Gap.x2),
        _Group(
          label: 'Time',
          children: [
            for (final p in DayPart.values)
              PortalSegment(
                label: p.label,
                tooltip: p.hours,
                selected: filter.hour == null && filter.dayPart == p,
                onTap: () => notifier.setDayPart(p),
              ),
          ],
        ),
      ]),
    );
    return floating
        ? filters
        : Container(
            width: double.infinity,
            decoration: const BoxDecoration(
              color: PortalColors.surface,
              border: Border(bottom: BorderSide(color: PortalColors.line)),
            ),
            child: filters,
          );
  }
}

class _Group extends StatelessWidget {
  const _Group({required this.label, required this.children});
  final String label;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => PortalSegments(children: [
        Padding(
          padding: const EdgeInsets.only(left: 12, right: Gap.half),
          child: Text(label, style: Theme.of(context).textTheme.bodySmall),
        ),
        ...children,
      ]);
}

/// Typed dates read day/month/year, as every client so far writes them.
/// Flutter's built-in English text expects the American order.
class _DayFirstDates extends DefaultMaterialLocalizations {
  const _DayFirstDates();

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

class _DayFirstDatesDelegate extends LocalizationsDelegate<MaterialLocalizations> {
  const _DayFirstDatesDelegate();

  @override
  bool isSupported(Locale locale) => true;

  @override
  Future<MaterialLocalizations> load(Locale locale) => SynchronousFuture(const _DayFirstDates());

  @override
  bool shouldReload(_DayFirstDatesDelegate old) => false;
}
