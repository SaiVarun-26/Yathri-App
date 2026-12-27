import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show DateFormat;

import '../portal_theme.dart';
import 'portal_widgets.dart';

/// A list of figures that can change smoothly into another.
@immutable
class _Series {
  const _Series(this.now, this.before);
  final List<double> now;
  final List<double> before;

  @override
  bool operator ==(Object other) =>
      other is _Series && listEquals(other.now, now) && listEquals(other.before, before);

  @override
  int get hashCode => Object.hash(Object.hashAll(now), Object.hashAll(before));
}

class _SeriesTween extends Tween<_Series> {
  _SeriesTween({super.begin, super.end});

  static List<double> _mix(List<double> a, List<double> b, double t) =>
      [for (var i = 0; i < b.length; i++) (i < a.length ? a[i] : 0) * (1 - t) + b[i] * t];

  @override
  _Series lerp(double t) => t == 1 ? end! : _Series(_mix(begin!.now, end!.now, t), _mix(begin!.before, end!.before, t));
}

/// Values over time as a line, with an area under it and an optional paler
/// line to compare with. Pointing at it reads out the values.
class CurveChart extends StatefulWidget {
  const CurveChart({
    super.key,
    required this.values,
    required this.labels,
    required this.describe,
    required this.meaning,
    this.before,
    this.marked = const [],
    this.until,
    this.height = 160,
    this.axis = true,
  });

  final List<int> values;

  /// Drawn as a dashed line behind the values.
  final List<int>? before;

  /// Under each point. Only as many are drawn as fit.
  final List<String> labels;

  /// Read out for one point: a title and what the value says.
  final (String, String) Function(int index) describe;

  /// The whole chart in a sentence, for screen readers.
  final String meaning;

  /// Points to single out, such as peak hours.
  final List<int> marked;

  /// The last point with a value yet. The line stops there.
  final int? until;
  final double height;

  /// Off for small multiples, which only compare shapes.
  final bool axis;

  @override
  State<CurveChart> createState() => _CurveChartState();
}

class _CurveChartState extends State<CurveChart> {
  int? _at;

  void _point(double x, double width) {
    final last = widget.values.length - 1;
    final i = last < 1 ? 0 : (x / width * last).round().clamp(0, last);
    if (i != _at) setState(() => _at = i);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = theme.textTheme.labelSmall!.copyWith(letterSpacing: 0);
    final scaler = MediaQuery.textScalerOf(context);
    final end = _Series(
      [for (final v in widget.values) v.toDouble()],
      [for (final v in widget.before ?? const <int>[]) v.toDouble()],
    );
    final top = niceCeiling([...widget.values, ...?widget.before].fold(0, math.max));
    final at = _at != null && _at! < widget.values.length ? _at : null;
    final below = widget.axis ? scaler.scale(16) + Gap.x1 : 0.0;

    return Semantics(
      label: widget.meaning,
      child: LayoutBuilder(
        builder: (context, box) => MouseRegion(
          onHover: (e) => _point(e.localPosition.dx, box.maxWidth),
          onExit: (_) => setState(() => _at = null),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: (e) => _point(e.localPosition.dx, box.maxWidth),
            child: SizedBox(
              width: box.maxWidth,
              height: widget.height + below,
              child: Stack(clipBehavior: Clip.none, children: [
                Positioned.fill(
                  child: RepaintBoundary(
                    child: TweenAnimationBuilder<_Series>(
                      tween: _SeriesTween(
                        begin: _Series(List.filled(end.now.length, 0), List.filled(end.before.length, 0)),
                        end: end,
                      ),
                      duration: Motion.of(context, Motion.data),
                      curve: Curves.easeOutCubic,
                      builder: (context, series, _) => CustomPaint(
                        painter: _CurvePainter(
                          series: series,
                          top: top,
                          labels: widget.labels,
                          marked: widget.marked,
                          until: widget.until,
                          at: at,
                          style: style,
                          scaler: scaler,
                          plot: widget.height,
                          axis: widget.axis,
                          count: (n) => formatCount(context, n),
                        ),
                      ),
                    ),
                  ),
                ),
                if (at != null)
                  _ReadOut(
                    x: widget.values.length < 2 ? 0 : box.maxWidth * at / (widget.values.length - 1),
                    width: box.maxWidth,
                    text: widget.describe(at),
                  ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// The next round number, so grid lines have readable values.
int niceCeiling(int most) {
  if (most <= 4) return 4;
  final power = math.pow(10, (math.log(most) / math.ln10).floor());
  for (final step in const [1, 1.6, 2, 3, 4, 6, 8, 10]) {
    final top = step * power;
    if (top >= most) return top.ceil();
  }
  return most;
}

/// A line through every point that never overshoots them, so the curve does
/// not suggest a value that is not there.
Path smoothLine(List<Offset> p) {
  final path = Path();
  if (p.isEmpty) return path;
  path.moveTo(p.first.dx, p.first.dy);
  if (p.length < 3) {
    for (final o in p.skip(1)) {
      path.lineTo(o.dx, o.dy);
    }
    return path;
  }
  final slope = [for (var i = 0; i < p.length - 1; i++) (p[i + 1].dy - p[i].dy) / (p[i + 1].dx - p[i].dx)];
  double tangent(int i) {
    if (i == 0) return slope.first;
    if (i == p.length - 1) return slope.last;
    final (a, b) = (slope[i - 1], slope[i]);
    return a * b <= 0 ? 0 : 2 * a * b / (a + b);
  }

  for (var i = 0; i < p.length - 1; i++) {
    final third = (p[i + 1].dx - p[i].dx) / 3;
    path.cubicTo(
      p[i].dx + third, p[i].dy + tangent(i) * third, //
      p[i + 1].dx - third, p[i + 1].dy - tangent(i + 1) * third, //
      p[i + 1].dx, p[i + 1].dy,
    );
  }
  return path;
}

class _CurvePainter extends CustomPainter {
  const _CurvePainter({
    required this.series,
    required this.top,
    required this.labels,
    required this.marked,
    required this.until,
    required this.at,
    required this.style,
    required this.scaler,
    required this.plot,
    required this.axis,
    required this.count,
  });

  final _Series series;
  final int top;
  final List<String> labels;
  final List<int> marked;
  final int? until;
  final int? at;
  final TextStyle style;
  final TextScaler scaler;

  /// Height of the plot itself, without the labels under it.
  final double plot;
  final bool axis;
  final String Function(int) count;

  @override
  void paint(Canvas canvas, Size size) {
    final n = series.now.length;
    double x(int i) => n < 2 ? size.width / 2 : size.width * i / (n - 1);
    double y(double v) => plot - (plot - 2) * v / top;
    TextPainter text(String s) =>
        TextPainter(text: TextSpan(text: s, style: style), textScaler: scaler, textDirection: TextDirection.ltr)..layout();
    final hair = Paint()
      ..color = PortalColors.line
      ..strokeWidth = 1;

    if (axis) {
      for (final v in [top ~/ 2, top]) {
        final at = y(v.toDouble()).roundToDouble() + 0.5;
        canvas.drawLine(Offset(0, at), Offset(size.width, at), hair);
      }
    }
    canvas.drawLine(Offset(0, plot + 0.5), Offset(size.width, plot + 0.5), hair);

    if (series.before.isNotEmpty) {
      final line = smoothLine([for (var i = 0; i < series.before.length; i++) Offset(x(i), y(series.before[i]))]);
      final paint = Paint()
        ..color = PortalColors.mark
        ..strokeWidth = 1.25
        ..style = PaintingStyle.stroke;
      for (final m in line.computeMetrics()) {
        for (var d = 0.0; d < m.length; d += 7) {
          canvas.drawPath(m.extractPath(d, d + 4), paint);
        }
      }
    }

    final points = [for (var i = 0; i < n && i <= (until ?? n); i++) Offset(x(i), y(series.now[i]))];
    final line = smoothLine(points);
    if (points.length > 1) {
      canvas.drawPath(
        Path.from(line)
          ..lineTo(points.last.dx, plot)
          ..lineTo(0, plot)
          ..close(),
        Paint()..color = PortalColors.accent.withValues(alpha: 0.08),
      );
    }
    canvas.drawPath(
      line,
      Paint()
        ..color = PortalColors.accent
        ..strokeWidth = axis ? 1.75 : 1.25
        ..strokeJoin = StrokeJoin.round
        ..style = PaintingStyle.stroke,
    );

    void dot(Offset o, double r) => canvas
      ..drawCircle(o, r + 1.5, Paint()..color = PortalColors.surface)
      ..drawCircle(o, r, Paint()..color = PortalColors.accent);
    if (points.length == 1) dot(points.single, 3);
    for (final i in marked) {
      if (i < points.length && marked.length < n) dot(points[i], 2.5);
    }
    final i = at;
    if (i != null && i < n) {
      canvas.drawLine(Offset(x(i), 0), Offset(x(i), plot), Paint()..color = PortalColors.mark);
      if (i < points.length) dot(points[i], 3.5);
    }
    if (!axis) return;

    // The scale sits on its own lines, over a sliver of white.
    for (final v in [top ~/ 2, top]) {
      final t = text(count(v));
      final o = Offset(0, y(v.toDouble()) + 2);
      canvas.drawRect(o & Size(t.width + 4, t.height), Paint()..color = PortalColors.surface.withValues(alpha: 0.8));
      t.paint(canvas, o);
    }
    var free = double.negativeInfinity;
    for (var i = 0; i < n && i < labels.length; i++) {
      if (labels[i].isEmpty) continue;
      final t = text(labels[i]);
      final left = (x(i) - t.width / 2).clamp(0.0, math.max<double>(0, size.width - t.width));
      if (left < free) continue;
      t.paint(canvas, Offset(left, plot + Gap.x1));
      free = left + t.width + Gap.x1;
    }
  }

  @override
  bool shouldRepaint(_CurvePainter old) =>
      old.series != series ||
      old.at != at ||
      old.until != until ||
      old.top != top ||
      old.scaler != scaler ||
      !listEquals(old.marked, marked) ||
      !listEquals(old.labels, labels);
}

/// The value under the pointer, kept inside the chart.
class _ReadOut extends StatelessWidget {
  const _ReadOut({required this.x, required this.width, required this.text});
  final double x;
  final double width;
  final (String, String) text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final right = x > width / 2;
    return Positioned(
      top: 0,
      left: right ? null : x + Gap.x1,
      right: right ? width - x + Gap.x1 : null,
      child: IgnorePointer(
        child: Container(
          constraints: BoxConstraints(maxWidth: math.max(96, width / 2)),
          padding: const EdgeInsets.all(Gap.x1),
          decoration: BoxDecoration(
            color: PortalColors.surface,
            border: Border.all(color: PortalColors.line),
            borderRadius: PortalTheme.radius,
            boxShadow: PortalTheme.shadow,
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Text(text.$1, style: theme.textTheme.bodySmall),
            Text(text.$2, style: theme.textTheme.labelMedium),
          ]),
        ),
      ),
    );
  }
}

/// "9 am".
String hourName(int hour) => '${hour % 12 == 0 ? 12 : hour % 12} ${hour % 24 < 12 ? 'am' : 'pm'}';

/// Trips by hour of day.
class HourChart extends StatelessWidget {
  const HourChart({super.key, required this.hourly, required this.peaks, this.before, this.until, this.height = 160});
  final List<int> hourly;
  final List<int> peaks;

  /// The day before, drawn as a dashed line.
  final List<int>? before;

  /// The hour in progress, if the day is not over.
  final int? until;
  final double height;

  @override
  Widget build(BuildContext context) {
    String trips(int n) => n == 0 ? 'under 5' : formatCount(context, n);
    String today(int h) => until != null && h > until! ? 'not yet' : trips(hourly[h]);
    return CurveChart(
      values: hourly,
      before: before,
      marked: peaks,
      until: until,
      height: height,
      labels: [for (var h = 0; h < 24; h++) h % 6 == 0 ? hourName(h) : ''],
      describe: (h) => (
        '${hourName(h)} to ${hourName(h + 1)}',
        before == null ? '${trips(hourly[h])} trips' : '${today(h)} today, ${trips(before![h])} yesterday',
      ),
      meaning: peaks.isEmpty
          ? 'Trips by hour. No clear peak.'
          : 'Trips by hour. Busiest at ${peaks.map(hourName).join(', ')}.',
    );
  }
}

/// A few values in the space of a word.
class Sparkline extends StatelessWidget {
  const Sparkline(this.values, {super.key, this.width = 72, this.height = 16});
  final List<int> values;
  final double width;
  final double height;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: CustomPaint(size: Size(width, height), painter: _SparkPainter(values)),
      );
}

class _SparkPainter extends CustomPainter {
  const _SparkPainter(this.values);
  final List<int> values;

  @override
  void paint(Canvas canvas, Size size) {
    if (values.length < 2) return;
    final most = math.max(1, values.fold(0, math.max));
    final points = [
      for (var i = 0; i < values.length; i++)
        Offset(2 + (size.width - 4) * i / (values.length - 1), size.height - 2 - (size.height - 4) * values[i] / most),
    ];
    canvas
      ..drawPath(
        smoothLine(points),
        Paint()
          ..color = PortalColors.inkMuted
          ..strokeWidth = 1.25
          ..style = PaintingStyle.stroke,
      )
      ..drawCircle(points.last, 2, Paint()..color = PortalColors.ink);
  }

  @override
  bool shouldRepaint(_SparkPainter old) => !listEquals(old.values, values);
}

/// A name, a bar and its value. The bar grows to its new length.
class BarRow extends StatelessWidget {
  const BarRow({
    super.key,
    required this.label,
    required this.share,
    required this.value,
    this.icon,
    this.onTap,
    this.strong = false,
  });
  final String label;

  /// Length of the bar, 0 to 1.
  final double share;
  final String value;
  final IconData? icon;
  final VoidCallback? onTap;

  /// Marks the row that matters now, such as today.
  final bool strong;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scaler = MediaQuery.textScalerOf(context);
    final row = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 32),
      child: LayoutBuilder(
        builder: (context, box) => Row(children: [
          if (icon != null) ...[Icon(icon, size: 16, color: PortalColors.inkMuted), const SizedBox(width: Gap.x1)],
          SizedBox(
            // Leaves room for the bar on small phones with large fonts.
            width: math.min(scaler.scale(104), box.maxWidth * 0.4),
            child: Text(label, style: theme.textTheme.bodyMedium?.copyWith(height: 16 / 13)),
          ),
          const SizedBox(width: Gap.x1),
          Expanded(
            child: Align(
              alignment: Alignment.centerLeft,
              child: TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: share.clamp(0.0, 1.0)),
                duration: Motion.of(context, Motion.data),
                curve: Curves.easeOutCubic,
                builder: (_, t, _) => FractionallySizedBox(
                  widthFactor: t,
                  child: Container(
                    height: 8,
                    decoration: BoxDecoration(
                      color: strong ? PortalColors.accent : PortalColors.mark,
                      borderRadius: const BorderRadius.horizontal(right: Radius.circular(1)),
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: Gap.x1),
          ConstrainedBox(
            constraints: BoxConstraints(minWidth: scaler.scale(40), maxWidth: box.maxWidth * 0.35),
            child: Text(value, style: theme.textTheme.labelLarge, textAlign: TextAlign.end),
          ),
        ]),
      ),
    );
    return onTap == null
        ? row
        : InkWell(onTap: onTap, child: Padding(padding: const EdgeInsets.symmetric(horizontal: Gap.x2), child: row));
  }
}

/// Trips on each day as a calendar: a column a week, from Monday down to
/// Sunday, darker for busier days.
class HeatCalendar extends StatelessWidget {
  const HeatCalendar({super.key, required this.days});

  /// Trips per day, oldest first. Quiet days are missing.
  final List<MapEntry<DateTime, int>> days;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (days.isEmpty) return Text('No day has 5 or more trips.', style: theme.textTheme.bodyMedium);
    // In UTC, where every day has 24 hours.
    DateTime day(DateTime d) => DateTime.utc(d.year, d.month, d.day);
    final trips = {for (final e in days) day(e.key): e.value};
    final first = day(days.first.key);
    final last = day(days.last.key);
    final monday = first.subtract(Duration(days: first.weekday - 1));
    final weeks = last.difference(monday).inDays ~/ 7 + 1;
    final most = trips.values.fold(0, math.max);
    final least = trips.values.fold(most, math.min);
    final scaler = MediaQuery.textScalerOf(context);
    final small = theme.textTheme.labelSmall!.copyWith(letterSpacing: 0);

    return LayoutBuilder(builder: (context, box) {
      final names = scaler.scale(32);
      final column = ((box.maxWidth - names) / weeks).clamp(14.0, 160.0);
      final row = scaler.scale(32);
      final wide = column >= scaler.scale(40);
      Widget cell(int week, int weekday) {
        final date = monday.add(Duration(days: week * 7 + weekday));
        if (date.isBefore(first) || date.isAfter(last)) return SizedBox(width: column, height: row);
        final n = trips[date];
        final t = n == null ? 0.0 : most == least ? 0.5 : (n - least) / (most - least);
        return Tooltip(
          message: '${DateFormat('EEE d MMM').format(date)}: ${n == null ? 'fewer than 5' : formatCount(context, n)} trips',
          child: Container(
            width: column,
            height: row,
            padding: const EdgeInsets.only(right: 2, bottom: 2),
            child: AnimatedContainer(
              duration: Motion.of(context, Motion.page),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: n == null ? PortalColors.canvas : PortalColors.quantity(0.08 + 0.72 * t),
                borderRadius: const BorderRadius.all(Radius.circular(2)),
              ),
              child: wide && n != null
                  ? Text(
                      formatCount(context, n),
                      maxLines: 1,
                      style: small.copyWith(color: t > 0.5 ? PortalColors.surface : PortalColors.ink),
                    )
                  : null,
            ),
          ),
        );
      }

      const weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
      return SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        // Opens at the latest week.
        reverse: true,
        child: ConstrainedBox(
          constraints: BoxConstraints(minWidth: box.maxWidth),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            for (var d = 0; d < 7; d++)
              Row(children: [
                SizedBox(
                  width: names,
                  height: row,
                  child: Align(alignment: Alignment.centerLeft, child: Text(weekdays[d], style: small)),
                ),
                for (var w = 0; w < weeks; w++) cell(w, d),
              ]),
            Row(children: [
              SizedBox(width: names),
              for (var w = 0; w < weeks; w++)
                SizedBox(
                  width: column,
                  child: wide || w % 5 == 0
                      ? Text(
                          DateFormat(wide ? 'd MMM' : 'MMM').format(monday.add(Duration(days: w * 7))),
                          style: small,
                          maxLines: 1,
                          softWrap: false,
                          overflow: TextOverflow.visible,
                        )
                      : null,
                ),
            ]),
          ]),
        ),
      );
    });
  }
}
