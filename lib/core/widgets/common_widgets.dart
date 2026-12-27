import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import 'sheet.dart';

/// The name of a page, with anything that belongs beside it.
class PageTitle extends StatelessWidget {
  const PageTitle(this.title, {super.key, this.trailing});
  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Row(children: [
          Expanded(
            child: Semantics(header: true, child: Text(title, style: Theme.of(context).textTheme.headlineLarge)),
          ),
          ?trailing,
        ]),
      );
}

class SectionHeader extends StatelessWidget {
  const SectionHeader(this.title, {super.key, this.trailing});
  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: Gaps.xxl, bottom: Gaps.m),
        child: Row(children: [
          Expanded(child: Semantics(header: true, child: Text(title, style: Theme.of(context).textTheme.titleLarge))),
          ?trailing,
        ]),
      );
}

/// A help button that explains the figures around it in everyday words.
class MeaningsButton extends StatelessWidget {
  const MeaningsButton(this.meanings, {super.key});

  /// Each figure's name, as shown on the screen, and what it means.
  final Map<String, String> meanings;

  @override
  Widget build(BuildContext context) => IconButton(
        tooltip: 'What these figures mean',
        icon: const Icon(Icons.help_outline_rounded, size: 22, color: AppColors.muted),
        onPressed: () => showAppSheet<void>(
          context,
          title: 'What these figures mean',
          builder: (context) {
            final text = Theme.of(context).textTheme;
            return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              for (final MapEntry(key: name, value: meaning) in meanings.entries) ...[
                Text(name, style: text.titleMedium),
                const SizedBox(height: 2),
                Text(meaning, style: text.bodyMedium?.copyWith(color: AppColors.muted)),
                const SizedBox(height: Gaps.l),
              ],
            ]);
          },
        ),
      );
}

/// One line that shrinks a little rather than breaking, for figures such as
/// "1 h 10 min" in a narrow column.
class FitText extends StatelessWidget {
  const FitText(this.text, {super.key, this.style});
  final String text;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) => FittedBox(
        fit: BoxFit.scaleDown,
        alignment: AlignmentDirectional.centerStart,
        child: Text(text, style: style, maxLines: 1),
      );
}

/// A figure over its name.
class Figure extends StatelessWidget {
  const Figure({super.key, required this.value, required this.label, this.color});
  final String value;
  final String label;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return MergeSemantics(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        FitText(value, style: text.headlineSmall?.copyWith(color: color)),
        const SizedBox(height: 2),
        Text(label, style: text.bodySmall),
      ]),
    );
  }
}

/// Figures in a grid, a (value, label) pair in each place. The columns become
/// fewer when large text needs the room.
class FigureGrid extends StatelessWidget {
  const FigureGrid({super.key, required this.figures, this.columns = 2});
  final List<(String, String)> figures;
  final int columns;

  @override
  Widget build(BuildContext context) {
    final scale = MediaQuery.textScalerOf(context).scale(10) / 10;
    final narrow = MediaQuery.sizeOf(context).width < 500;
    final across = narrow && scale > 1.6 ? 1 : narrow && scale > 1.25 ? columns.clamp(1, 2) : columns;
    return Column(children: [
      for (var i = 0; i < figures.length; i += across) ...[
        if (i > 0) const SizedBox(height: 20),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          for (var c = i; c < i + across; c++) ...[
            if (c > i) const SizedBox(width: Gaps.l),
            Expanded(
              child: c < figures.length ? Figure(value: figures[c].$1, label: figures[c].$2) : const SizedBox.shrink(),
            ),
          ],
        ]),
      ],
    ]);
  }
}

class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.icon, required this.title, required this.message, this.action});
  final IconData icon;
  final String title;
  final String message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 340),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: Gaps.xl, vertical: Gaps.xxl),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, color: AppColors.faint, size: 36),
            const SizedBox(height: Gaps.l),
            Text(title, style: text.titleLarge, textAlign: TextAlign.center),
            const SizedBox(height: 6),
            Text(message, style: text.bodyMedium?.copyWith(color: AppColors.muted), textAlign: TextAlign.center),
            if (action != null) ...[const SizedBox(height: Gaps.l), action!],
          ]),
        ),
      ),
    );
  }
}

/// Keeps lines readable on tablets, foldables and landscape phones instead of
/// stretching panels across the whole screen.
class ReadableWidth extends StatelessWidget {
  const ReadableWidth({super.key, required this.child, this.maxWidth = 680});
  final Widget child;
  final double maxWidth;

  @override
  Widget build(BuildContext context) => Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(constraints: BoxConstraints(maxWidth: maxWidth), child: child),
      );
}

/// One line of chips that scrolls sideways. Its height follows the font size,
/// so labels are never cut off.
class ChipStrip extends StatelessWidget {
  const ChipStrip({super.key, required this.children, this.padding = EdgeInsets.zero});
  final List<Widget> children;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
        // Keeps its sideways position apart from the page's saved scroll position.
        key: const PageStorageKey('chips'),
        scrollDirection: Axis.horizontal,
        padding: padding,
        child: Row(children: [
          for (var i = 0; i < children.length; i++) ...[if (i > 0) const SizedBox(width: Gaps.s), children[i]],
        ]),
      );
}

/// A word or two about the thing beside it.
class Tag extends StatelessWidget {
  const Tag(this.label, {super.key, this.color = AppColors.muted, this.background = AppColors.well});
  const Tag.warning(this.label, {super.key})
      : color = AppColors.warningText,
        background = AppColors.warningSoft;
  final String label;
  final Color color;
  final Color background;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(6)),
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(color: color, fontFeatures: AppTheme.figures),
        ),
      );
}

/// How far along something is. Moves to a new value instead of jumping.
class ProgressBar extends StatelessWidget {
  const ProgressBar(this.value, {super.key, this.color = AppColors.accent, this.height = 6});
  final double value;
  final Color color;
  final double height;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(end: value),
        duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : Motion.slow,
        curve: Motion.curve,
        builder: (_, v, _) => LinearProgressIndicator(
          value: v,
          minHeight: height,
          color: color,
          borderRadius: BorderRadius.circular(height / 2),
        ),
      );
}

/// The label of a button, or a spinner while it works.
class BusyLabel extends StatelessWidget {
  const BusyLabel(this.label, {super.key, required this.busy, this.color = AppColors.muted});
  final String label;
  final bool busy;
  final Color color;

  @override
  Widget build(BuildContext context) => busy
      ? SizedBox.square(
          dimension: 20,
          child: CircularProgressIndicator(strokeWidth: 2.2, color: color, semanticsLabel: label),
        )
      : Text(label, textAlign: TextAlign.center);
}
