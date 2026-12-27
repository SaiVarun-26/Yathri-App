import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

/// A white surface with a fine outline. Flat on purpose: nothing here floats.
class Panel extends StatelessWidget {
  const Panel({super.key, required this.child, this.padding = const EdgeInsets.all(Gaps.l), this.color, this.onTap});

  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? color;
  final VoidCallback? onTap;

  static const shape = RoundedRectangleBorder(
    side: BorderSide(color: AppColors.line),
    borderRadius: BorderRadius.all(Radius.circular(Gaps.radius)),
  );

  @override
  Widget build(BuildContext context) => Material(
        color: color ?? AppColors.surface,
        shape: shape,
        clipBehavior: onTap == null ? Clip.none : Clip.antiAlias,
        child: onTap == null
            ? Padding(padding: padding, child: child)
            : InkWell(onTap: onTap, child: Padding(padding: padding, child: child)),
      );
}

/// Rows in one panel with a line between them. The usual way to show a list
/// of settings or facts.
class PanelList extends StatelessWidget {
  const PanelList({super.key, required this.children, this.inset = Gaps.l});
  final List<Widget> children;

  /// Where the lines begin, so they can line up with the text beside an icon.
  final double inset;

  @override
  Widget build(BuildContext context) => Material(
        color: AppColors.surface,
        shape: Panel.shape,
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < children.length; i++) ...[
              if (i > 0) Divider(indent: inset, endIndent: Gaps.l),
              children[i],
            ],
          ],
        ),
      );
}

/// One row: an icon if there is one, what it is, and what it holds or does.
class PanelRow extends StatelessWidget {
  const PanelRow({
    super.key,
    required this.title,
    this.subtitle,
    this.icon,
    this.value,
    this.trailing,
    this.onTap,
    this.color,
    this.chevron,
  });

  final String title;
  final String? subtitle;
  final IconData? icon;

  /// Short text at the end of the row.
  final String? value;
  final Widget? trailing;
  final VoidCallback? onTap;

  /// For a row that does something serious, such as deleting.
  final Color? color;

  /// An arrow for rows that lead to another page. On by default when the row
  /// can be tapped and has nothing else at its end.
  final bool? chevron;

  /// Where a line under a row with an icon should begin.
  static const iconInset = 52.0;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final arrow = chevron ?? (onTap != null && trailing == null && color == null);
    final amount = value == null ? null : Text(value!, style: text.bodyMedium?.copyWith(color: AppColors.muted));
    final name = Text(title, style: text.titleSmall?.copyWith(color: color));
    return Semantics(
      button: onTap != null,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 56),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: Gaps.l, vertical: Gaps.m),
            child: Row(children: [
              if (icon != null) ...[Icon(icon, size: 22, color: color ?? AppColors.muted), const SizedBox(width: 14)],
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
                  // Side by side, or the value underneath when both do not fit.
                  if (amount == null)
                    name
                  else
                    Wrap(alignment: WrapAlignment.spaceBetween, spacing: Gaps.l, runSpacing: 2, children: [name, amount]),
                  if (subtitle != null) ...[const SizedBox(height: 2), Text(subtitle!, style: text.bodySmall)],
                ]),
              ),
              if (trailing != null) ...[const SizedBox(width: Gaps.m), trailing!],
              if (arrow) ...[
                const SizedBox(width: Gaps.xs),
                const Icon(Icons.chevron_right_rounded, size: 20, color: AppColors.faint),
              ],
            ]),
          ),
        ),
      ),
    );
  }
}

/// A row that turns something on or off. The whole row can be tapped.
class SwitchRow extends StatelessWidget {
  const SwitchRow({super.key, required this.title, required this.value, required this.onChanged, this.subtitle, this.icon});
  final String title;
  final String? subtitle;
  final IconData? icon;
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) => MergeSemantics(
        child: PanelRow(
          title: title,
          subtitle: subtitle,
          icon: icon,
          chevron: false,
          onTap: onChanged == null ? null : () => onChanged!(!value),
          trailing: Switch(value: value, onChanged: onChanged),
        ),
      );
}

/// An icon on a quiet square.
class IconTile extends StatelessWidget {
  const IconTile(this.icon, {super.key, this.size = 40, this.color = AppColors.ink, this.background = AppColors.well});
  final IconData icon;
  final double size;
  final Color color;
  final Color background;

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(size * 0.28)),
        child: Icon(icon, color: color, size: size * 0.52),
      );
}
