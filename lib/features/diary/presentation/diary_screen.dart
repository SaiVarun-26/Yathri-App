import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/common_widgets.dart';
import '../../../core/widgets/skeleton.dart';
import '../../analytics/domain/period_stats.dart';
import '../../analytics/providers/analytics_providers.dart';
import '../../fuel/domain/fuel_profile.dart';
import '../../fuel/providers/fuel_providers.dart';
import '../../trips/presentation/widgets/trip_row.dart';
import '../../trips/providers/trip_providers.dart';
import '../domain/diary_filter.dart';
import '../domain/diary_page.dart';
import '../providers/diary_providers.dart';

/// Every trip ever recorded, newest first, with a search and quick dates.
class DiaryScreen extends ConsumerWidget {
  const DiaryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hasTrips = ref.watch(tripListProvider.select((t) => t.isNotEmpty));
    final loading = ref.watch(tripsProvider.select((t) => t.isLoading && !t.hasValue));
    return SafeArea(
      child: CustomScrollView(
        key: const PageStorageKey('diary'),
        physics: const AlwaysScrollableScrollPhysics(),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        slivers: [
          const SliverPadding(
            padding: EdgeInsets.fromLTRB(Gaps.page, Gaps.m, Gaps.page, Gaps.m),
            sliver: SliverToBoxAdapter(child: PageTitle('Travel diary')),
          ),
          if (loading)
            const SliverPadding(
              padding: EdgeInsets.symmetric(horizontal: Gaps.page),
              sliver: SliverToBoxAdapter(child: TripListSkeleton(rows: 6)),
            )
          else ...[
            if (hasTrips) ...[
              const SliverPadding(
                padding: EdgeInsets.symmetric(horizontal: Gaps.page),
                sliver: SliverToBoxAdapter(child: _SearchField()),
              ),
              const SliverToBoxAdapter(child: _FilterBar()),
              const SliverPadding(
                padding: EdgeInsets.fromLTRB(Gaps.page, Gaps.l, Gaps.page, 0),
                sliver: SliverToBoxAdapter(child: _Totals()),
              ),
            ],
            const _Days(),
          ],
        ],
      ),
    );
  }
}

/// The trips, a day at a time. Days are built as they scroll into view, so
/// years of travel cost no more than a week.
class _Days extends ConsumerWidget {
  const _Days();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final entries = ref.watch(diaryPageProvider);
    if (entries.isEmpty) return const _Nothing();
    final today = ref.watch(dayProvider);
    final text = Theme.of(context).textTheme;
    return SliverPadding(
      padding: const EdgeInsets.fromLTRB(Gaps.page, 0, Gaps.page, Gaps.xxl),
      sliver: SliverList.builder(
        itemCount: entries.length,
        itemBuilder: (context, i) => switch (entries[i]) {
          DiaryMonth(:final month, :final trips, :final km, :final cost) => Padding(
              padding: const EdgeInsets.only(top: Gaps.xxl),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Semantics(header: true, child: Text(DateFormat('MMMM y').format(month), style: text.headlineSmall)),
                const SizedBox(height: 2),
                Text(
                  [_trips(trips), Fmt.km(km), if (cost >= 1) '${Fmt.rupees(cost)} spent'].join(' · '),
                  style: text.bodySmall,
                ),
              ]),
            ),
          DiaryDay(:final day, :final trips, :final km) => Column(
              key: ValueKey(day),
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: Gaps.xl, bottom: Gaps.s),
                  child: Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: Gaps.m,
                    children: [
                      Semantics(header: true, child: Text(Fmt.dayHeading(day, today), style: text.titleMedium)),
                      Text(
                        '${_trips(trips.length)} · ${Fmt.km(km)}',
                        style: text.bodySmall?.copyWith(fontFeatures: AppTheme.figures),
                      ),
                    ],
                  ),
                ),
                TripList(trips: trips),
              ],
            ),
        },
      ),
    );
  }
}

String _trips(int n) => '$n ${n == 1 ? 'trip' : 'trips'}';

class _Nothing extends ConsumerWidget {
  const _Nothing();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final query = ref.watch(diaryQueryProvider).trim();
    final hasTrips = ref.watch(tripListProvider.select((t) => t.isNotEmpty));
    return SliverToBoxAdapter(
      child: query.isNotEmpty
          ? EmptyState(
              icon: Icons.search_off_rounded,
              title: 'Nothing found',
              message: 'No trips match "$query". Try a place or a way of travelling.',
            )
          : EmptyState(
              icon: Icons.menu_book_outlined,
              title: hasTrips ? 'No trips' : 'Your diary is empty',
              message: ref.watch(diaryFilterProvider).emptyMessage,
            ),
    );
  }
}

/// What the trips below add up to.
class _Totals extends ConsumerWidget {
  const _Totals();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final trips = ref.watch(diaryTripsProvider);
    if (trips.isEmpty) return const SizedBox.shrink();
    final profile = ref.watch(fuelProfileValueProvider);
    final fuel = FuelCalculator.totalFuel(trips, profile);
    return Text(
      [
        _trips(trips.length),
        Fmt.km(trips.fold(0.0, (a, t) => a + t.distanceKm)),
        if (profile.vehicleType != VehicleType.none && fuel >= 1) '${Fmt.rupees(fuel)} on fuel',
      ].join(' · '),
      style: Theme.of(context).textTheme.bodySmall,
    );
  }
}

/// Search by place name or transport mode. Local only, like the diary.
class _SearchField extends ConsumerStatefulWidget {
  const _SearchField();

  @override
  ConsumerState<_SearchField> createState() => _SearchFieldState();
}

class _SearchFieldState extends ConsumerState<_SearchField> {
  late final _query = TextEditingController(text: ref.read(diaryQueryProvider));

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => TextField(
        controller: _query,
        textInputAction: TextInputAction.search,
        onChanged: ref.read(diaryQueryProvider.notifier).set,
        decoration: InputDecoration(
          hintText: 'Search places or transport',
          prefixIcon: const Icon(Icons.search_rounded, size: 22, color: AppColors.muted),
          suffixIcon: ValueListenableBuilder(
            valueListenable: _query,
            builder: (_, value, _) => value.text.isEmpty
                ? const SizedBox.shrink()
                : IconButton(
                    tooltip: 'Clear search',
                    icon: const Icon(Icons.close_rounded, size: 20),
                    onPressed: () {
                      _query.clear();
                      ref.read(diaryQueryProvider.notifier).clear();
                    },
                  ),
          ),
        ),
      );
}

class _FilterBar extends ConsumerWidget {
  const _FilterBar();

  Future<void> _pickDates(BuildContext context, WidgetRef ref) async {
    final notifier = ref.read(diaryFilterProvider.notifier);
    final filter = ref.read(diaryFilterProvider);
    final now = DateTime.now();
    final trips = ref.read(tripListProvider);
    final earliest = trips.isEmpty ? now : trips.map((t) => t.startTime).reduce((a, b) => a.isBefore(b) ? a : b);
    final range = await showDateRangePicker(
      context: context,
      firstDate: DateRanges.startOfDay(earliest),
      lastDate: now,
      initialDateRange: filter.customFrom != null && filter.customTo != null
          ? DateTimeRange(start: filter.customFrom!, end: filter.customTo!)
          : null,
      helpText: 'Choose a day, or a start and end day',
    );
    if (range != null) notifier.selectDates(range.start, range.end);
  }

  static String _label(DiaryFilter filter, DiaryFilterKind kind) {
    final (from, to) = (filter.customFrom, filter.customTo);
    if (kind != DiaryFilterKind.custom || filter.kind != kind || from == null || to == null) return kind.label;
    final day = DateFormat('d MMM');
    return DateRanges.startOfDay(from) == DateRanges.startOfDay(to)
        ? day.format(from)
        : '${day.format(from)} – ${day.format(to)}';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final filter = ref.watch(diaryFilterProvider);
    return ChipStrip(
      padding: const EdgeInsets.fromLTRB(Gaps.page, Gaps.s, Gaps.page, 0),
      children: [
        for (final kind in DiaryFilterKind.values)
          ChoiceChip(
            avatar: kind == DiaryFilterKind.custom
                ? Icon(
                    Icons.calendar_today_outlined,
                    size: 16,
                    color: filter.kind == kind ? AppColors.accent : AppColors.muted,
                  )
                : null,
            label: Text(_label(filter, kind)),
            selected: filter.kind == kind,
            onSelected: (_) => kind == DiaryFilterKind.custom
                ? _pickDates(context, ref)
                : ref.read(diaryFilterProvider.notifier).select(kind),
          ),
      ],
    );
  }
}
