import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../domain/city_traffic.dart';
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
  const PortalFigure({super.key, required this.value, required this.label, this.colour});
  final String value;
  final String label;
  final Color? colour;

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
        Text(label, style: theme.textTheme.bodySmall),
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
          final columns = (box.maxWidth / target).floor().clamp(1, children.length);
          final width = (box.maxWidth - 16 * (columns - 1)) / columns;
          return Wrap(
            spacing: 16,
            runSpacing: 16,
            children: [for (final c in children) SizedBox(width: width, child: c)],
          );
        },
      );
}

/// Congestion as a word with a colour, never colour alone.
class CongestionTag extends StatelessWidget {
  const CongestionTag(this.level, {super.key});
  final CongestionLevel? level;

  @override
  Widget build(BuildContext context) {
    final colour = PortalColors.congestion(level);
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Container(width: 8, height: 8, decoration: BoxDecoration(color: colour, shape: BoxShape.circle)),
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

/// Trips by hour of day. Labels sit in their own row, each wide enough for
/// three bars, so they never wrap however narrow the chart gets.
class HourChart extends StatelessWidget {
  const HourChart({super.key, required this.hourly, required this.peaks, this.height = 120});
  final List<int> hourly;
  final List<int> peaks;
  final double height;

  static String label(int hour) => '${hour % 12 == 0 ? 12 : hour % 12} ${hour < 12 ? 'am' : 'pm'}';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final max = hourly.fold<int>(0, (a, b) => b > a ? b : a);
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
                  message: '${label(h)}: ${hourly[h] == 0 ? 'fewer than 5 trips' : '${hourly[h]} trips'}',
                  child: SizedBox(
                    height: height,
                    child: Align(
                      alignment: Alignment.bottomCenter,
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 350),
                        curve: Curves.easeOutCubic,
                        height: max == 0 ? 1 : 1 + (height - 1) * hourly[h] / max,
                        margin: const EdgeInsets.symmetric(horizontal: 1),
                        decoration: BoxDecoration(
                          color: peaks.contains(h) ? PortalColors.density(0.55) : PortalColors.bar,
                          borderRadius: const BorderRadius.vertical(top: Radius.circular(2)),
                        ),
                      ),
                    ),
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
