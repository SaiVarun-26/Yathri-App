import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/common_widgets.dart';
import '../../analytics/providers/analytics_providers.dart';
import '../../fuel/providers/fuel_providers.dart';
import '../../milestones/presentation/milestone_card_view.dart';
import '../../places/providers/places_providers.dart';
import '../../trips/presentation/mode_visuals.dart';
import '../../trips/providers/trip_providers.dart';
import '../domain/travel_report.dart';

/// Month and year summaries in the style of a "Wrapped" card, shareable as a
/// picture. Everything is built on the phone from the user's own trips.
class ReportScreen extends ConsumerStatefulWidget {
  const ReportScreen({super.key});

  @override
  ConsumerState<ReportScreen> createState() => _ReportScreenState();
}

class _ReportScreenState extends ConsumerState<ReportScreen> {
  final _cardKey = GlobalKey();
  bool _yearly = false;
  int _selected = 0;
  bool _sharing = false;

  Future<void> _share(TravelReport report) async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _sharing = true);
    try {
      final boundary = _cardKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
      if (boundary == null) return;
      final image = await boundary.toImage(pixelRatio: 3);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      if (bytes == null) return;
      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/flowatlas-report.png');
      await file.writeAsBytes(bytes.buffer.asUint8List(), flush: true);
      await SharePlus.instance.share(ShareParams(files: [XFile(file.path)], text: report.shareText));
    } catch (_) {
      messenger.showSnackBar(const SnackBar(content: Text('Could not create the picture. Please try again.')));
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final trips = ref.watch(tripListProvider);
    final profile = ref.watch(fuelProfileValueProvider);
    final namer = ref.watch(placeNamerProvider);
    final weekly = ref.watch(weeklyMilestoneProvider);

    final months = TravelReportBuilder.months(trips);
    final years = TravelReportBuilder.years(trips);
    final periods = _yearly ? years.length : months.length;
    final index = _selected.clamp(0, periods == 0 ? 0 : periods - 1);

    TravelReport? report;
    if (periods > 0) {
      report = _yearly
          ? TravelReportBuilder.year(trips, years[index], profile, namer)
          : TravelReportBuilder.month(trips, months[index], profile, namer);
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Reports')),
      body: ReadableWidth(
        child: ListView(
          padding: EdgeInsets.fromLTRB(Gaps.page, Gaps.xs, Gaps.page, MediaQuery.paddingOf(context).bottom + Gaps.xxl),
          children: [
            if (report == null)
              const Padding(
                padding: EdgeInsets.only(top: 48),
                child: EmptyState(
                  icon: Icons.auto_stories_outlined,
                  title: 'No reports yet',
                  message: 'Your first monthly report appears after your first trip.',
                ),
              )
            else ...[
              SegmentedButton<bool>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(value: false, label: Text('Month')),
                  ButtonSegment(value: true, label: Text('Year')),
                ],
                selected: {_yearly},
                onSelectionChanged: (s) => setState(() {
                  _yearly = s.first;
                  _selected = 0;
                }),
              ),
              const SizedBox(height: Gaps.m),
              ChipStrip(children: [
                for (var i = 0; i < periods; i++)
                  ChoiceChip(
                    label: Text(_yearly ? '${years[i]}' : DateFormat('MMM y').format(months[i])),
                    selected: i == index,
                    onSelected: (_) => setState(() => _selected = i),
                  ),
              ]),
              const SizedBox(height: Gaps.l),
              RepaintBoundary(key: _cardKey, child: _ReportCard(report: report)),
              const SizedBox(height: Gaps.l),
              FilledButton(
                onPressed: _sharing ? null : () => _share(report!),
                child: BusyLabel('Share as picture', busy: _sharing),
              ),
            ],
            if (weekly != null) ...[const SectionHeader('This week'), MilestoneCardView(card: weekly)],
            const SizedBox(height: Gaps.l),
            Text(
              'Reports are made on your phone. Only the picture you choose to share leaves it.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}

class _ReportCard extends StatelessWidget {
  const _ReportCard({required this.report});
  final TravelReport report;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    const white = AppColors.surface;
    const quiet = MilestoneCardView.quiet;

    return Material(
      color: AppColors.accentDeep,
      borderRadius: BorderRadius.circular(Gaps.radius),
      child: Padding(
        padding: const EdgeInsets.all(Gaps.xl),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(report.period, style: text.bodySmall?.copyWith(color: quiet)),
          const SizedBox(height: Gaps.xs),
          Text(report.title, style: text.headlineMedium?.copyWith(color: white)),
          const SizedBox(height: Gaps.xl),
          for (var i = 0; i < report.highlights.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: Gaps.m),
              // The distance is the headline; the rest reads as a short list.
              child: Text(
                report.highlights[i],
                style: i == 0
                    ? text.headlineSmall?.copyWith(color: white)
                    : text.bodyLarge?.copyWith(color: const Color(0xFFDCE7DE)),
              ),
            ),
          const SizedBox(height: Gaps.m),
          Row(children: [
            Expanded(child: Text('FlowAtlas', style: text.labelMedium?.copyWith(color: quiet))),
            if (report.topMode case final mode?) Icon(mode.icon, size: 22, color: AppColors.gold),
          ]),
        ]),
      ),
    );
  }
}
