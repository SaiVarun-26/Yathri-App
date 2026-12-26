import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/common_widgets.dart';
import '../../analytics/domain/period_stats.dart';
import '../../analytics/providers/analytics_providers.dart';
import '../../fuel/domain/fuel_profile.dart';
import '../../fuel/providers/fuel_providers.dart';
import '../../trips/domain/trip.dart';
import '../../trips/presentation/widgets/trip_card.dart';
import '../../trips/providers/trip_providers.dart';
import '../domain/diary_filter.dart';
import '../providers/diary_providers.dart';

/// Every trip ever recorded, newest first, with quick date filters.
class DiaryScreen extends ConsumerWidget {
  const DiaryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final everything = ref.watch(tripListProvider);
    final filter = ref.watch(diaryFilterProvider);
    final query = ref.watch(diaryQueryProvider);
    final trips = ref.watch(diaryTripsProvider);
    final now = ref.watch(nowProvider);
    final profile = ref.watch(fuelProfileValueProvider);

    final items = _flatten(trips, now, profile);

    return SafeArea(
      child: CustomScrollView(
        physics: const BouncingScrollPhysics(
          parent: AlwaysScrollableScrollPhysics(),
        ),
        slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 16, 24, 12),
              child: Text('Travel diary', style: theme.textTheme.displaySmall),
            ),
          ),
          if (everything.isNotEmpty) ...[
            SliverToBoxAdapter(child: _SearchField(initial: query)),
            SliverToBoxAdapter(
              child: _FilterBar(filter: filter, everything: everything),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 14, 24, 0),
                child: Text(
                  _summaryLine(trips, profile),
                  style: theme.textTheme.bodySmall,
                ),
              ),
            ),
          ],
          if (trips.isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              child: Center(
                child: EmptyState(
                  icon: Icons.menu_book_rounded,
                  title: query.trim().isNotEmpty
                      ? 'Nothing found'
                      : everything.isEmpty
                      ? 'Your diary is empty'
                      : 'Nothing here',
                  message: query.trim().isNotEmpty
                      ? 'No trips match "${query.trim()}". Try a place or transport mode.'
                      : filter.emptyMessage,
                ),
              ),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
              sliver: SliverList.builder(
                itemCount: items.length,
                itemBuilder: (context, i) => switch (items[i]) {
                  _MonthHeader(
                    :final month,
                    :final count,
                    :final km,
                    :final cost,
                  ) =>
                    Padding(
                      padding: const EdgeInsets.fromLTRB(4, 24, 4, 0),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            DateFormat('MMMM y').format(month),
                            style: theme.textTheme.titleLarge?.copyWith(
                              color: AppColors.forest,
                            ),
                          ),
                          Text(
                            [
                              '$count ${count == 1 ? 'trip' : 'trips'}',
                              Fmt.km(km),
                              if (cost >= 1) Fmt.rupees(cost),
                            ].join(' · '),
                            style: theme.textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                  _DayHeader(:final day, :final count, :final km) =>
                    SectionHeader(
                      Fmt.dayHeading(day, now),
                      trailing: Text(
                        '$count ${count == 1 ? 'trip' : 'trips'} · ${Fmt.km(km)}',
                        style: theme.textTheme.bodySmall,
                      ),
                    ),
                  _TripItem(:final trip) => Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: TripCard(trip: trip),
                  ),
                },
              ),
            ),
        ],
      ),
    );
  }

  static String _summaryLine(List<Trip> trips, FuelProfile profile) {
    if (trips.isEmpty) return '';
    final km = trips.fold(0.0, (a, t) => a + t.distanceKm);
    final fuel = FuelCalculator.totalFuel(trips, profile);
    final parts = [
      '${trips.length} ${trips.length == 1 ? 'trip' : 'trips'}',
      Fmt.km(km),
      if (profile.vehicleType != VehicleType.none && fuel >= 1)
        '${Fmt.rupees(fuel)} fuel',
    ];
    return parts.join(' · ');
  }

  /// Month headings, day headings and trips in one list, so a long history
  /// scrolls smoothly without nesting lists.
  static List<_Item> _flatten(
    List<Trip> trips,
    DateTime now,
    FuelProfile profile,
  ) {
    final out = <_Item>[];
    DateTime? month;
    DateTime? day;
    final byDay = <DateTime, List<Trip>>{};
    for (final t in trips) {
      byDay.putIfAbsent(DateRanges.startOfDay(t.startTime), () => []).add(t);
    }
    final days = byDay.keys.toList()..sort((a, b) => b.compareTo(a));
    final spansMonths =
        {for (final d in days) DateTime(d.year, d.month)}.length > 1;

    // Totals for each month heading, over the trips currently shown.
    final monthTotals = <DateTime, (int, double, double)>{};
    for (final t in trips) {
      final m = DateTime(t.startTime.year, t.startTime.month);
      final (count, km, cost) = monthTotals[m] ?? (0, 0.0, 0.0);
      monthTotals[m] = (
        count + 1,
        km + t.distanceKm,
        cost + FuelCalculator.tripCost(t, profile),
      );
    }

    for (final d in days) {
      final m = DateTime(d.year, d.month);
      if (spansMonths && m != month) {
        final (count, km, cost) = monthTotals[m] ?? (0, 0.0, 0.0);
        out.add(_MonthHeader(m, count, km, cost));
        month = m;
      }
      if (d != day) {
        final list = byDay[d]!;
        out.add(
          _DayHeader(
            d,
            list.length,
            list.fold(0.0, (a, t) => a + t.distanceKm),
          ),
        );
        day = d;
      }
      out.addAll(byDay[d]!.map(_TripItem.new));
    }
    return out;
  }
}

sealed class _Item {
  const _Item();
}

class _MonthHeader extends _Item {
  const _MonthHeader(this.month, this.count, this.km, this.cost);
  final DateTime month;
  final int count;
  final double km;
  final double cost;
}

class _DayHeader extends _Item {
  const _DayHeader(this.day, this.count, this.km);
  final DateTime day;
  final int count;
  final double km;
}

class _TripItem extends _Item {
  const _TripItem(this.trip);
  final Trip trip;
}

/// Search by place name or transport mode. Local only, like the diary.
class _SearchField extends ConsumerStatefulWidget {
  const _SearchField({required this.initial});
  final String initial;

  @override
  ConsumerState<_SearchField> createState() => _SearchFieldState();
}

class _SearchFieldState extends ConsumerState<_SearchField> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initial,
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final hasText = _controller.text.isNotEmpty;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
      child: TextField(
        controller: _controller,
        textInputAction: TextInputAction.search,
        onChanged: (v) => ref.read(diaryQueryProvider.notifier).set(v),
        decoration: InputDecoration(
          hintText: 'Search a place or transport mode',
          prefixIcon: const Icon(Icons.search_rounded),
          suffixIcon: hasText
              ? IconButton(
                  tooltip: 'Clear search',
                  icon: const Icon(Icons.close_rounded),
                  onPressed: () {
                    _controller.clear();
                    ref.read(diaryQueryProvider.notifier).clear();
                    setState(() {});
                  },
                )
              : null,
          filled: true,
          fillColor: AppColors.naturalWhite,
          isDense: true,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(18),
            borderSide: const BorderSide(color: AppColors.line),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(18),
            borderSide: const BorderSide(color: AppColors.line),
          ),
        ),
      ),
    );
  }
}

class _FilterBar extends ConsumerWidget {
  const _FilterBar({required this.filter, required this.everything});
  final DiaryFilter filter;
  final List<Trip> everything;

  Future<void> _pickDates(BuildContext context, WidgetRef ref) async {
    final notifier = ref.read(diaryFilterProvider.notifier);
    final now = DateTime.now();
    final earliest = everything
        .map((t) => t.startTime)
        .reduce((a, b) => a.isBefore(b) ? a : b);
    final range = await showDateRangePicker(
      context: context,
      firstDate: DateTime(earliest.year, earliest.month, earliest.day),
      lastDate: now,
      initialDateRange: filter.customFrom != null && filter.customTo != null
          ? DateTimeRange(start: filter.customFrom!, end: filter.customTo!)
          : null,
      helpText: 'Choose a day, or a start and end day',
    );
    if (range != null) notifier.selectDates(range.start, range.end);
  }

  String _label(DiaryFilterKind kind) {
    if (kind == DiaryFilterKind.custom &&
        filter.kind == DiaryFilterKind.custom &&
        filter.customFrom != null) {
      final f = DateFormat('d MMM');
      final from = filter.customFrom!;
      final to = filter.customTo!;
      return DateRanges.startOfDay(from) == DateRanges.startOfDay(to)
          ? f.format(from)
          : '${f.format(from)} – ${f.format(to)}';
    }
    return kind.label;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return SizedBox(
      height: 40,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.symmetric(horizontal: 20),
        itemCount: DiaryFilterKind.values.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, i) {
          final kind = DiaryFilterKind.values[i];
          final selected = filter.kind == kind;
          return ChoiceChip(
            avatar: kind == DiaryFilterKind.custom
                ? Icon(
                    Icons.calendar_month_rounded,
                    size: 18,
                    color: selected ? AppColors.naturalWhite : AppColors.forest,
                  )
                : null,
            label: Text(_label(kind)),
            selected: selected,
            showCheckmark: false,
            selectedColor: AppColors.forest,
            backgroundColor: AppColors.naturalWhite,
            side: const BorderSide(color: AppColors.line),
            labelStyle: TextStyle(
              color: selected ? AppColors.naturalWhite : AppColors.ink,
            ),
            onSelected: (_) => kind == DiaryFilterKind.custom
                ? _pickDates(context, ref)
                : ref.read(diaryFilterProvider.notifier).select(kind),
          );
        },
      ),
    );
  }
}
