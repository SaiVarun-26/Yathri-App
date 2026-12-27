import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

class SectionHeader extends StatelessWidget {
  const SectionHeader(this.title, {super.key, this.trailing});
  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 28, 4, 12),
      child: Row(
        children: [
          Expanded(
            child: Text(title, style: Theme.of(context).textTheme.titleLarge),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

/// A help button that explains the figures around it in everyday words.
class MeaningsButton extends StatelessWidget {
  const MeaningsButton(this.meanings, {super.key});

  /// Each figure's name, as shown on the screen, and what it means.
  final Map<String, String> meanings;

  @override
  Widget build(BuildContext context) => IconButton(
        tooltip: 'What these figures mean',
        icon: const Icon(Icons.help_outline_rounded, color: AppColors.inkMuted),
        onPressed: () => showModalBottomSheet<void>(
          context: context,
          showDragHandle: true,
          isScrollControlled: true,
          builder: _sheet,
        ),
      );

  Widget _sheet(BuildContext context) {
    final theme = Theme.of(context);
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('What these figures mean', style: theme.textTheme.titleLarge),
            for (final MapEntry(key: name, value: meaning) in meanings.entries) ...[
              const SizedBox(height: 16),
              Text(name, style: theme.textTheme.titleMedium),
              const SizedBox(height: 2),
              Text(meaning, style: theme.textTheme.bodyMedium),
            ],
          ],
        ),
      ),
    );
  }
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

class StatTile extends StatelessWidget {
  const StatTile({
    super.key,
    required this.value,
    required this.label,
    this.accent,
  });
  final String value;
  final String label;
  final Color? accent;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // The gap keeps it clear of the figure beside it.
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          FitText(
            value,
            style: theme.textTheme.titleLarge?.copyWith(
              color: accent ?? AppColors.forest,
              fontSize: 22,
            ),
          ),
          const SizedBox(height: 2),
          Text(label, style: theme.textTheme.bodySmall),
        ],
      ),
    );
  }
}

/// Facts in a grid, two per row: a big number over a small label.
/// [tiles] are (value, label) pairs. Put it inside a card.
class StatGrid extends StatelessWidget {
  const StatGrid({super.key, required this.tiles, this.rowGap = 20});
  final List<(String, String)> tiles;
  final double rowGap;

  @override
  Widget build(BuildContext context) {
    // Two columns of double-size text no longer fit on a phone.
    final scale = MediaQuery.textScalerOf(context).scale(10) / 10;
    if (scale > 1.6 && MediaQuery.sizeOf(context).width < 500) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < tiles.length; i++) ...[
            if (i > 0) SizedBox(height: rowGap),
            StatTile(value: tiles[i].$1, label: tiles[i].$2),
          ],
        ],
      );
    }

    final rows = <Widget>[];
    for (var i = 0; i < tiles.length; i += 2) {
      final left = tiles[i];
      final right = i + 1 < tiles.length ? tiles[i + 1] : null;
      if (rows.isNotEmpty) rows.add(SizedBox(height: rowGap));
      rows.add(
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: StatTile(value: left.$1, label: left.$2),
            ),
            Expanded(
              child: right == null
                  ? const SizedBox.shrink()
                  : StatTile(value: right.$1, label: right.$2),
            ),
          ],
        ),
      );
    }
    return Column(children: rows);
  }
}

class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
  });
  final IconData icon;
  final String title;
  final String message;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 72,
            height: 72,
            decoration: const BoxDecoration(
              color: AppColors.forestSoft,
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: AppColors.forest, size: 34),
          ),
          const SizedBox(height: 16),
          Text(
            title,
            style: theme.textTheme.titleMedium,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 6),
          Text(
            message,
            style: theme.textTheme.bodySmall,
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}

/// Keeps lines readable on tablets, foldables and landscape phones instead of
/// stretching cards across the whole screen.
class ReadableWidth extends StatelessWidget {
  const ReadableWidth({super.key, required this.child, this.maxWidth = 720});
  final Widget child;
  final double maxWidth;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.topCenter,
    child: ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth),
      child: child,
    ),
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
    physics: const BouncingScrollPhysics(),
    padding: padding,
    child: Row(
      children: [
        for (var i = 0; i < children.length; i++) ...[
          if (i > 0) const SizedBox(width: 8),
          children[i],
        ],
      ],
    ),
  );
}

/// Small coloured pill.
class Pill extends StatelessWidget {
  const Pill(
    this.text, {
    super.key,
    this.color = AppColors.forest,
    this.background = AppColors.forestSoft,
  });
  final String text;
  final Color color;
  final Color background;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          color: color,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
