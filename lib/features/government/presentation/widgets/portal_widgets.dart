import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/area_traffic.dart';
import '../../domain/region_config.dart';
import '../../providers/admin_providers.dart';
import '../portal_theme.dart';

/// Flat bordered surface used for every block of figures.
class PortalPanel extends StatelessWidget {
  const PortalPanel({super.key, required this.child, this.padding = const EdgeInsets.all(16)});
  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) => Card(child: Padding(padding: padding, child: child));
}

class PortalHeading extends StatelessWidget {
  const PortalHeading(this.title, {super.key, this.note});
  final String title;
  final String? note;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(0, 20, 0, 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Semantics(header: true, child: Text(title, style: theme.textTheme.titleMedium)),
        if (note != null) Text(note!, style: theme.textTheme.bodySmall),
      ]),
    );
  }
}

/// A figure over its label.
class PortalFigure extends StatelessWidget {
  const PortalFigure({super.key, required this.value, required this.label, this.colour, this.note});
  final String value;
  final String label;
  final Color? colour;

  /// A short comparison or explanation under the label.
  final String? note;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(value,
            style: theme.textTheme.headlineMedium?.copyWith(
              fontSize: 20,
              color: colour,
              fontFeatures: const [FontFeature.tabularFigures()],
            )),
        const SizedBox(height: 2),
        Text(label, style: theme.textTheme.bodySmall?.copyWith(color: PortalColors.ink)),
        if (note != null) Text(note!, style: theme.textTheme.bodySmall),
      ],
    );
  }
}

/// Figures that wrap to as many columns as fit.
class PortalFigures extends StatelessWidget {
  const PortalFigures({super.key, required this.children, this.minWidth = 132});
  final List<Widget> children;
  final double minWidth;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, box) {
          final target = MediaQuery.textScalerOf(context).scale(minWidth);
          final n = children.length;
          var columns = (box.maxWidth / target).floor().clamp(1, n);
          // Even rows if they come close: eight figures as 4 and 4, not 7 and 1.
          for (var c = columns; c > 1 && c * 2 >= columns; c--) {
            if (n % c == 0) {
              columns = c;
              break;
            }
          }
          final width = (box.maxWidth - 16 * (columns - 1)) / columns;
          return Wrap(
            spacing: 16,
            runSpacing: 16,
            children: [for (final c in children) SizedBox(width: width, child: c)],
          );
        },
      );
}

/// Choices side by side in one outline, of which one is on.
class PortalSegments extends StatelessWidget {
  const PortalSegments({super.key, required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => DecoratedBox(
        decoration: BoxDecoration(
          border: Border.all(color: PortalColors.line),
          borderRadius: BorderRadius.circular(4),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(3),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            for (var i = 0; i < children.length; i++) ...[
              if (i > 0) const SizedBox(height: 32, child: VerticalDivider(width: 1)),
              children[i],
            ],
          ]),
        ),
      );
}

class PortalSegment extends StatelessWidget {
  const PortalSegment({super.key, required this.label, required this.selected, required this.onTap, this.tooltip});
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

class StatusDot extends StatelessWidget {
  const StatusDot(this.colour, {super.key});
  final Color colour;

  @override
  Widget build(BuildContext context) =>
      Container(width: 8, height: 8, decoration: BoxDecoration(color: colour, shape: BoxShape.circle));
}

/// Congestion as a word with a colour, never colour alone.
class CongestionTag extends StatelessWidget {
  const CongestionTag(this.level, {super.key});
  final CongestionLevel? level;

  @override
  Widget build(BuildContext context) {
    final colour = PortalColors.congestion(level);
    return Row(mainAxisSize: MainAxisSize.min, children: [
      StatusDot(colour),
      const SizedBox(width: 6),
      Flexible(
        child: Text(
          level?.label ?? 'Too few trips',
          style: Theme.of(context).textTheme.bodySmall?.copyWith(color: colour, fontWeight: FontWeight.w600),
        ),
      ),
    ]);
  }
}

/// Page of figures, kept to a readable width on large monitors.
class PortalPage extends StatelessWidget {
  const PortalPage({super.key, required this.name, required this.children});

  /// Identifies the page's saved scroll position.
  final String name;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final side = box.maxWidth > 1180 ? (box.maxWidth - 1140) / 2 : 20.0;
        return ListView(
          key: PageStorageKey('portal-$name'),
          padding: EdgeInsets.fromLTRB(side, 20, side, 32),
          children: children,
        );
      });
}

@immutable
class PortalBar {
  const PortalBar(this.label, this.value, this.tooltip);
  final String label;
  final int value;
  final String tooltip;
}

/// A bar per day or month. Only as many labels are drawn as fit.
class PortalBars extends StatelessWidget {
  const PortalBars({super.key, required this.bars, this.height = 120, this.showValues = false});
  final List<PortalBar> bars;
  final double height;
  final bool showValues;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodySmall;
    final max = bars.fold<int>(1, (a, b) => b.value > a ? b.value : a);
    return LayoutBuilder(builder: (context, box) {
      final slot = box.maxWidth / bars.length;
      final every = (MediaQuery.textScalerOf(context).scale(52) / slot).ceil();
      final values = showValues && every == 1;
      return Column(children: [
        Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          for (final b in bars)
            Expanded(
              child: Tooltip(
                message: b.tooltip,
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  if (values) Text(b.value == 0 ? '–' : formatCount(context, b.value), style: style, maxLines: 1),
                  Container(
                    constraints: const BoxConstraints(maxWidth: 48),
                    height: 1 + (height - 1) * b.value / max,
                    margin: const EdgeInsets.symmetric(horizontal: 1),
                    decoration: const BoxDecoration(
                      color: PortalColors.bar,
                      borderRadius: BorderRadius.vertical(top: Radius.circular(2)),
                    ),
                  ),
                ]),
              ),
            ),
        ]),
        const Divider(),
        const SizedBox(height: 4),
        Row(children: [
          for (var i = 0; i < bars.length; i += every)
            Expanded(
              flex: math.min(every, bars.length - i),
              child: Text(
                bars[i].label,
                style: style,
                maxLines: 1,
                overflow: TextOverflow.fade,
                softWrap: false,
                textAlign: every == 1 ? TextAlign.center : TextAlign.start,
              ),
            ),
        ]),
      ]);
    });
  }
}

/// "1,23,456" or "123,456", as numbers are written in the region.
String formatCount(BuildContext context, int n) => regionConfigOf(context).count(n);

/// The region's settings, which are fixed while its dashboard is open.
RegionConfig regionConfigOf(BuildContext context) =>
    ProviderScope.containerOf(context, listen: false).read(regionProvider).config;

/// Trips by hour of day. Labels sit in their own row, each wide enough for
/// three bars, so they never wrap however narrow the chart gets.
class HourChart extends StatelessWidget {
  const HourChart({super.key, required this.hourly, required this.peaks, this.height = 120, this.before});
  final List<int> hourly;
  final List<int> peaks;

  /// The day before, drawn as a pale bar behind each hour.
  final List<int>? before;
  final double height;

  static String label(int hour) => '${hour % 12 == 0 ? 12 : hour % 12} ${hour < 12 ? 'am' : 'pm'}';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final max = [...hourly, ...?before].fold<int>(0, (a, b) => b > a ? b : a);
    double tall(int n) => max == 0 ? 1 : 1 + (height - 1) * n / max;
    String trips(int n) => n == 0 ? 'fewer than 5 trips' : '${formatCount(context, n)} trips';
    return Semantics(
      label: peaks.isEmpty
          ? 'Trips by hour. No clear peak.'
          : 'Trips by hour. Busiest at ${peaks.map(label).join(', ')}.',
      child: Column(children: [
        SizedBox(
          height: height,
          child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            for (var h = 0; h < 24; h++)
              Expanded(
                child: Tooltip(
                  message: before == null
                      ? '${label(h)}: ${trips(hourly[h])}'
                      : '${label(h)}: today ${trips(hourly[h])}, yesterday ${trips(before![h])}',
                  child: SizedBox(
                    height: height,
                    child: Stack(alignment: Alignment.bottomCenter, children: [
                      if (before != null)
                        Container(
                          height: tall(before![h]),
                          margin: const EdgeInsets.symmetric(horizontal: 1),
                          color: PortalColors.line,
                        ),
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 350),
                        curve: Curves.easeOutCubic,
                        height: tall(hourly[h]),
                        margin: EdgeInsets.symmetric(horizontal: before == null ? 1 : 3),
                        decoration: BoxDecoration(
                          color: peaks.contains(h) ? PortalColors.density(0.55) : PortalColors.bar,
                          borderRadius: const BorderRadius.vertical(top: Radius.circular(2)),
                        ),
                      ),
                    ]),
                  ),
                ),
              ),
          ]),
        ),
        const Divider(),
        const SizedBox(height: 4),
        Row(children: [
          for (final h in const [0, 6, 12, 18])
            Expanded(
              child: Text(label(h), style: theme.textTheme.bodySmall, maxLines: 1, overflow: TextOverflow.fade),
            ),
        ]),
      ]),
    );
  }
}

/// A labelled share: name, bar, percentage.
class ShareRow extends StatelessWidget {
  const ShareRow({super.key, required this.icon, required this.label, required this.share});
  final IconData icon;
  final String label;
  final double share;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scaler = MediaQuery.textScalerOf(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: LayoutBuilder(
        builder: (context, box) => Row(children: [
          Icon(icon, size: 18, color: PortalColors.inkMuted),
          const SizedBox(width: 10),
          SizedBox(
            // Leaves room for the bar on small phones with large fonts.
            width: math.min(scaler.scale(96), box.maxWidth * 0.4),
            child: Text(label, style: theme.textTheme.bodyMedium),
          ),
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(2),
              child: LinearProgressIndicator(
                value: share,
                minHeight: 8,
                backgroundColor: PortalColors.hover,
                color: PortalColors.accent,
              ),
            ),
          ),
          const SizedBox(width: 10),
          SizedBox(
            width: scaler.scale(38),
            child: Text('${(share * 100).round()}%', textAlign: TextAlign.end, style: theme.textTheme.bodyMedium),
          ),
        ]),
      ),
    );
  }
}
