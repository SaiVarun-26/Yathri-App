import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/area_traffic.dart';
import '../../domain/region_config.dart';
import '../../providers/admin_providers.dart';
import '../portal_theme.dart';

/// "1,23,456" or "123,456", as numbers are written in the region.
String formatCount(BuildContext context, int n) => regionConfigOf(context).count(n);

/// The region's settings, which are fixed while its dashboard is open.
RegionConfig regionConfigOf(BuildContext context) =>
    ProviderScope.containerOf(context, listen: false).read(regionProvider).config;

/// "+5.2%". Null when either side has too few trips to compare.
String? changeText(double? now, double? before) =>
    now == null || before == null || now <= 0 || before <= 0 ? null : signedPercent(now / before - 1);

/// "+5.2%", "−0.4%" or "0.0%".
String signedPercent(double change) {
  final size = (change.abs() * 100).toStringAsFixed(1);
  return '${size == '0.0' ? '' : change > 0 ? '+' : '−'}$size%';
}

/// Fades, sharpens and rises into place once, when it first appears.
class Reveal extends StatelessWidget {
  const Reveal({super.key, required this.child, this.blur = true});
  final Widget child;

  /// Off for the map, which is too large to blur smoothly.
  final bool blur;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: Motion.of(context, Motion.page),
        curve: Motion.curve,
        builder: (_, t, child) => Opacity(
          opacity: t,
          child: Transform.translate(
            offset: Offset(0, 8 * (1 - t)),
            child: ImageFiltered(
              enabled: blur && t < 1,
              imageFilter: ImageFilter.blur(sigmaX: 4 * (1 - t), sigmaY: 4 * (1 - t)),
              child: child,
            ),
          ),
        ),
        child: child,
      );
}

/// A number that counts to its new value instead of jumping.
class Count extends StatelessWidget {
  const Count(this.value, this.format, {super.key, this.style, this.missing = '–'});
  final num? value;
  final String Function(num) format;
  final TextStyle? style;

  /// Shown when there is no value.
  final String missing;

  @override
  Widget build(BuildContext context) {
    final to = value;
    if (to == null) return Text(missing, style: style);
    return Semantics(
      label: format(to),
      excludeSemantics: true,
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: to.toDouble()),
        duration: Motion.of(context, Motion.data),
        curve: Curves.easeOutCubic,
        builder: (_, v, _) => Text(format(v == to ? to : v), style: style, maxLines: 1, softWrap: false),
      ),
    );
  }
}

/// A flat, bordered block with an optional heading of its own.
class PortalPanel extends StatelessWidget {
  const PortalPanel({
    super.key,
    this.title,
    this.note,
    this.padding = const EdgeInsets.all(Gap.x2),
    required this.child,
  });

  final String? title;
  final String? note;

  /// Around [child] only. The heading keeps its own.
  final EdgeInsetsGeometry padding;
  final Widget child;

  @override
  Widget build(BuildContext context) => DecoratedBox(
        decoration: BoxDecoration(
          color: PortalColors.surface,
          border: Border.all(color: PortalColors.line),
          borderRadius: PortalTheme.radius,
        ),
        child: Material(
          type: MaterialType.transparency,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
            if (title != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(Gap.x2, Gap.x2, Gap.x2, 0),
                child: PortalHeading(title!, note: note),
              ),
            Padding(padding: padding, child: child),
          ]),
        ),
      );
}

class PortalHeading extends StatelessWidget {
  const PortalHeading(this.title, {super.key, this.note});
  final String title;
  final String? note;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Semantics(header: true, child: Text(title, style: theme.textTheme.titleMedium)),
      if (note != null) ...[const SizedBox(height: Gap.half), Text(note!, style: theme.textTheme.bodySmall)],
    ]);
  }
}

/// A figure under its label.
class PortalFigure extends StatelessWidget {
  const PortalFigure({
    super.key,
    required this.label,
    required this.value,
    required this.format,
    this.note,
    this.level,
    this.missing = '–',
  });

  /// A figure in words, or one that should not count.
  const PortalFigure.text({super.key, required this.label, required String text, this.note, this.level})
      : value = null,
        missing = text,
        format = _plain;

  static String _plain(num n) => '$n';

  final String label;
  final num? value;
  final String Function(num) format;

  /// A short comparison or explanation.
  final String? note;

  /// Marks the figure with how heavy traffic is.
  final CongestionLevel? level;
  final String missing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
      Text(label, style: theme.textTheme.bodySmall),
      const SizedBox(height: Gap.x1),
      Row(children: [
        Flexible(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Count(value, format, missing: missing, style: theme.textTheme.headlineMedium),
          ),
        ),
        if (level != null) ...[const SizedBox(width: Gap.x1), StatusDot(PortalColors.congestion(level))],
      ]),
      if (note != null) ...[const SizedBox(height: Gap.half), Text(note!, style: theme.textTheme.bodySmall)],
    ]);
  }
}

/// Figures side by side in one strip, in as many columns as fit.
class PortalFigures extends StatelessWidget {
  const PortalFigures({super.key, required this.children, this.minWidth = 136});
  final List<Widget> children;
  final double minWidth;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final target = MediaQuery.textScalerOf(context).scale(minWidth) + Gap.x2;
        final n = children.length;
        var columns = ((box.maxWidth + Gap.x2) / target).floor().clamp(1, n);
        // Even rows if they come close: eight figures as 4 and 4, not 7 and 1.
        for (var c = columns; c > 1 && c * 2 >= columns; c--) {
          if (n % c == 0) {
            columns = c;
            break;
          }
        }
        final width = (box.maxWidth - Gap.x2 * (columns - 1)) / columns;
        return Wrap(
          spacing: Gap.x2,
          runSpacing: Gap.x3,
          children: [for (final c in children) SizedBox(width: width, child: c)],
        );
      });
}

/// One line of an executive summary: what it is, the figure, and how it
/// compares.
class SummaryRow extends StatelessWidget {
  const SummaryRow({super.key, required this.label, required this.value, this.change, this.level, this.meaning});
  final String label;
  final Widget value;

  /// Leaves room for one if it is empty. Null where nothing is compared.
  final String? change;
  final CongestionLevel? level;

  /// Explains the figure on hover or a long press.
  final String? meaning;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final row = Container(
      constraints: const BoxConstraints(minHeight: 32),
      padding: const EdgeInsets.symmetric(vertical: Gap.half),
      decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: PortalColors.line))),
      child: Row(children: [
        Expanded(flex: change == null ? 1 : 3, child: Text(label, style: theme.textTheme.bodySmall)),
        const SizedBox(width: Gap.x1),
        Expanded(
          flex: change == null ? 1 : 2,
          child: Row(mainAxisAlignment: MainAxisAlignment.end, children: [
            if (level != null) ...[StatusDot(PortalColors.congestion(level)), const SizedBox(width: Gap.x1)],
            Flexible(
              child: DefaultTextStyle.merge(
                style: theme.textTheme.labelLarge,
                textAlign: TextAlign.end,
                child: value,
              ),
            ),
          ]),
        ),
        if (change != null)
          SizedBox(
            width: MediaQuery.textScalerOf(context).scale(56),
            child: Text(change!, style: theme.textTheme.bodySmall, textAlign: TextAlign.end, maxLines: 1),
          ),
      ]),
    );
    return meaning == null ? row : Tooltip(message: meaning, child: row);
  }
}

/// Choices side by side in one outline, of which one is on.
class PortalSegments extends StatelessWidget {
  const PortalSegments({super.key, required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => DecoratedBox(
        decoration: BoxDecoration(
          color: PortalColors.surface,
          border: Border.all(color: PortalColors.line),
          borderRadius: PortalTheme.radius,
        ),
        child: ClipRRect(
          borderRadius: PortalTheme.radius,
          // Large text on a phone can need more room than there is.
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(mainAxisSize: MainAxisSize.min, children: children),
          ),
        ),
      );
}

class PortalSegment extends StatelessWidget {
  const PortalSegment({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.tooltip,
    this.meaning,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final String? tooltip;

  /// Read out instead of [label], where that is too short to stand alone.
  final String? meaning;

  @override
  Widget build(BuildContext context) {
    final option = Semantics(
      button: true,
      selected: selected,
      label: meaning,
      excludeSemantics: meaning != null,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onTap,
          child: AnimatedContainer(
            duration: Motion.of(context, Motion.hover),
            curve: Motion.curve,
            color: selected ? PortalColors.accent.withValues(alpha: 0.1) : PortalColors.accent.withValues(alpha: 0),
            constraints: BoxConstraints(minHeight: PortalTheme.control - 2),
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Align(
              widthFactor: 1,
              heightFactor: 1,
              child: Text(
                label,
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      color: selected ? PortalColors.accent : PortalColors.ink,
                      height: 1.35,
                    ),
              ),
            ),
          ),
        ),
      ),
    );
    return tooltip == null ? option : Tooltip(message: tooltip, child: option);
  }
}

class StatusDot extends StatelessWidget {
  const StatusDot(this.colour, {super.key});
  final Color colour;

  @override
  Widget build(BuildContext context) => AnimatedContainer(
        duration: Motion.of(context, Motion.hover),
        width: 8,
        height: 8,
        decoration: BoxDecoration(color: colour, shape: BoxShape.circle),
      );
}

/// Congestion as a word beside its colour, never colour alone.
class CongestionTag extends StatelessWidget {
  const CongestionTag(this.level, {super.key});
  final CongestionLevel? level;

  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        StatusDot(PortalColors.congestion(level)),
        const SizedBox(width: Gap.x1),
        Flexible(child: Text(level?.label ?? 'Too few trips', style: Theme.of(context).textTheme.labelMedium)),
      ]);
}

/// A page of panels, which use the whole window up to a very wide monitor.
class PortalPage extends StatelessWidget {
  const PortalPage({super.key, required this.name, required this.children});

  /// Identifies the page's saved scroll position.
  final String name;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final edge = box.maxWidth < 720 ? Gap.x2 : Gap.x3;
        final side = math.max(edge, (box.maxWidth - 2160) / 2);
        return ListView.separated(
          key: PageStorageKey('portal-$name'),
          padding: EdgeInsets.fromLTRB(side, edge, side, Gap.x4),
          itemCount: children.length,
          separatorBuilder: (_, _) => const SizedBox(height: Gap.x2),
          itemBuilder: (_, i) => children[i],
        );
      });
}

/// Panels side by side in the given proportions, or one under the other where
/// that would squeeze them.
class PortalRow extends StatelessWidget {
  const PortalRow({super.key, required this.children, this.from = 960});

  /// Each panel with its share of the width.
  final List<(int, Widget)> children;

  /// The narrowest page that fits them side by side.
  final double from;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        if (box.maxWidth < MediaQuery.textScalerOf(context).scale(from)) {
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (var i = 0; i < children.length; i++) ...[if (i > 0) const SizedBox(height: Gap.x2), children[i].$2],
          ]);
        }
        return _SameHeight(shares: [for (final c in children) c.$1], children: [for (final c in children) c.$2]);
      });
}

/// Lays its children out in a row, all as tall as the tallest. [Row] can only
/// do that for children that know their height before they are laid out, which
/// anything with a [LayoutBuilder] does not.
class _SameHeight extends MultiChildRenderObjectWidget {
  const _SameHeight({required this.shares, required super.children});

  /// Of the width, for each child.
  final List<int> shares;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderSameHeight(shares);

  @override
  void updateRenderObject(BuildContext context, _RenderSameHeight renderObject) => renderObject.shares = shares;
}

class _Place extends ContainerBoxParentData<RenderBox> {}

class _RenderSameHeight extends RenderBox
    with ContainerRenderObjectMixin<RenderBox, _Place>, RenderBoxContainerDefaultsMixin<RenderBox, _Place> {
  _RenderSameHeight(this._shares);

  List<int> _shares;
  set shares(List<int> value) {
    if (listEquals(value, _shares)) return;
    _shares = value;
    markNeedsLayout();
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _Place) child.parentData = _Place();
  }

  @override
  void performLayout() {
    final room = constraints.maxWidth - Gap.x2 * (childCount - 1);
    final all = _shares.fold(0, (a, b) => a + b);
    var tallest = 0.0;
    // Once to find the tallest, then again for all of them to match it.
    for (final last in const [false, true]) {
      var x = 0.0;
      var i = 0;
      for (var child = firstChild; child != null; child = childAfter(child)) {
        final width = room * _shares[i++] / all;
        child.layout(
          BoxConstraints(minWidth: width, maxWidth: width, minHeight: last ? tallest : 0),
          parentUsesSize: true,
        );
        (child.parentData! as _Place).offset = Offset(x, 0);
        x += width + Gap.x2;
        tallest = math.max(tallest, child.size.height);
      }
    }
    size = constraints.constrain(Size(constraints.maxWidth, tallest));
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);

  @override
  void paint(PaintingContext context, Offset offset) => defaultPaint(context, offset);
}

/// A quiet sign that something is on its way.
class PortalLoader extends StatelessWidget {
  const PortalLoader({super.key});

  @override
  Widget build(BuildContext context) => const SizedBox(width: 160, child: LinearProgressIndicator());
}

/// Says why there is nothing to see, and what to do about it.
class PortalNotice extends StatelessWidget {
  const PortalNotice({super.key, required this.title, required this.message, this.action});
  final String title;
  final String message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(Gap.x3),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 400),
          child: PortalPanel(
            padding: const EdgeInsets.all(Gap.x3),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Text(title, style: theme.textTheme.titleLarge),
              const SizedBox(height: Gap.x1),
              Text(message, style: theme.textTheme.bodyMedium),
              if (action != null) ...[const SizedBox(height: Gap.x2), action!],
            ]),
          ),
        ),
      ),
    );
  }
}
