import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../portal_theme.dart';

@immutable
class PortalColumn {
  const PortalColumn(this.label, {this.numeric = true, this.width});
  final String label;

  /// Lined up on the right, and first sorted from the largest.
  final bool numeric;

  /// The narrowest it gets. Worked out from the label if not given.
  final double? width;
}

@immutable
class PortalTableRow {
  const PortalTableRow({required this.cells, this.values, this.onTap, this.lead});
  final List<String> cells;

  /// What each column sorts by, a number or a word. Null goes last. The words
  /// in [cells] are used if not given.
  final List<Comparable<dynamic>?>? values;
  final VoidCallback? onTap;

  /// Drawn before the first cell.
  final Widget? lead;
}

/// A dense table that sorts by any column and can be searched. It scrolls
/// sideways where it does not fit.
class PortalTable extends StatefulWidget {
  const PortalTable({
    super.key,
    required this.name,
    required this.columns,
    required this.rows,
    this.sortBy,
    this.ascending = false,
    this.search,
  });

  /// Identifies the table's saved scroll position.
  final String name;
  final List<PortalColumn> columns;
  final List<PortalTableRow> rows;

  /// The column it opens sorted by. Without one, rows keep their order and the
  /// headings do nothing.
  final int? sortBy;
  final bool ascending;

  /// Hint in the search field, such as "Find a district". No field without it.
  final String? search;

  @override
  State<PortalTable> createState() => _PortalTableState();
}

class _PortalTableState extends State<PortalTable> {
  late int? _column = widget.sortBy;
  late bool _ascending = widget.ascending;
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  static Comparable<dynamic>? _value(PortalTableRow row, int column) =>
      row.values == null ? row.cells[column].toLowerCase() : row.values![column];

  List<PortalTableRow> get _rows {
    final words = _search.text.trim().toLowerCase();
    final rows = [
      for (final r in widget.rows)
        if (words.isEmpty || r.cells.any((c) => c.toLowerCase().contains(words))) r,
    ];
    final column = _column;
    if (column == null) return rows;
    // Rows that tie keep the order they came in.
    final order = {for (var i = 0; i < rows.length; i++) rows[i]: i};
    return rows
      ..sort((a, b) {
        final (x, y) = (_value(a, column), _value(b, column));
        final tie = order[a]!.compareTo(order[b]!);
        if (x == null || y == null) return x == y ? tie : (x == null ? 1 : -1);
        final by = (_ascending ? 1 : -1) * x.compareTo(y);
        return by == 0 ? tie : by;
      });
  }

  void _sort(int column) => setState(() {
        _ascending = _column == column ? !_ascending : !widget.columns[column].numeric;
        _column = column;
      });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scaler = MediaQuery.textScalerOf(context);
    final columns = widget.columns;
    final widths = [
      for (final c in columns)
        scaler.scale(c.width ?? math.max(64, c.label.length * 7.0 + (widget.sortBy == null ? 0 : 16))),
    ];
    final needed = widths.fold(0.0, (a, b) => a + b) + Gap.x3 * (columns.length - 1) + Gap.x4;
    final rows = _rows;

    Widget line(List<Widget> cells, {double height = 32}) => Padding(
          padding: const EdgeInsets.symmetric(horizontal: Gap.x2),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: scaler.scale(height)),
            child: Row(children: [
              for (var i = 0; i < cells.length; i++) ...[
                if (i > 0) const SizedBox(width: Gap.x3),
                Expanded(
                  flex: widths[i].round(),
                  child: Align(
                    alignment: columns[i].numeric ? Alignment.centerRight : Alignment.centerLeft,
                    child: cells[i],
                  ),
                ),
              ],
            ]),
          ),
        );

    Widget heading(int i) {
      final c = columns[i];
      final on = _column == i;
      final label = Text(
        c.label,
        style: theme.textTheme.labelMedium?.copyWith(color: on ? PortalColors.ink : PortalColors.inkMuted),
        textAlign: c.numeric ? TextAlign.end : TextAlign.start,
      );
      if (widget.sortBy == null) return Semantics(header: true, child: label);
      final arrow = AnimatedOpacity(
        opacity: on ? 1 : 0,
        duration: Motion.of(context, Motion.hover),
        child: AnimatedRotation(
          turns: on && _ascending ? 0.5 : 0,
          duration: Motion.of(context, Motion.hover),
          child: const Icon(Icons.arrow_downward_rounded, size: 12, color: PortalColors.ink),
        ),
      );
      return Semantics(
        header: true,
        button: true,
        label: on ? '${c.label}, sorted ${_ascending ? 'up' : 'down'}' : 'Sort by ${c.label}',
        excludeSemantics: true,
        child: InkWell(
          onTap: () => _sort(i),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: scaler.scale(32)),
            child: Row(
              mainAxisAlignment: c.numeric ? MainAxisAlignment.end : MainAxisAlignment.start,
              children: c.numeric
                  ? [arrow, const SizedBox(width: Gap.half), Flexible(child: label)]
                  : [Flexible(child: label), const SizedBox(width: Gap.half), arrow],
            ),
          ),
        ),
      );
    }

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
      if (widget.search != null)
        Padding(
          padding: const EdgeInsets.fromLTRB(Gap.x2, 0, Gap.x2, Gap.x1),
          child: Row(children: [
            Flexible(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 280),
                child: TextField(
                  controller: _search,
                  onChanged: (_) => setState(() {}),
                  style: theme.textTheme.bodyMedium,
                  decoration: InputDecoration(
                    hintText: widget.search,
                    contentPadding: const EdgeInsets.symmetric(horizontal: Gap.x1, vertical: Gap.x1),
                    prefixIcon: const Icon(Icons.search_rounded, size: 16, color: PortalColors.inkMuted),
                    prefixIconConstraints: const BoxConstraints(minWidth: 32),
                  ),
                ),
              ),
            ),
            const SizedBox(width: Gap.x2),
            Text(
              rows.length == widget.rows.length ? '${rows.length} rows' : '${rows.length} of ${widget.rows.length} rows',
              style: theme.textTheme.bodySmall,
            ),
          ]),
        ),
      LayoutBuilder(
        builder: (context, box) => SingleChildScrollView(
          key: PageStorageKey('table-${widget.name}'),
          scrollDirection: Axis.horizontal,
          child: SizedBox(
            width: math.max(box.maxWidth, needed),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              DecoratedBox(
                decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: PortalColors.line))),
                child: line([for (var i = 0; i < columns.length; i++) heading(i)]),
              ),
              for (final r in rows)
                _HoverRow(
                  onTap: r.onTap,
                  child: line([
                    for (var i = 0; i < columns.length; i++)
                      _cell(
                        i == 0 ? r.lead : null,
                        Text(
                          r.cells[i],
                          style: i == 0 ? theme.textTheme.titleSmall : theme.textTheme.bodyMedium?.copyWith(height: 16 / 13),
                          textAlign: columns[i].numeric ? TextAlign.end : TextAlign.start,
                        ),
                      ),
                  ]),
                ),
              if (rows.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(Gap.x2),
                  child: Text('Nothing matches "${_search.text.trim()}".', style: theme.textTheme.bodySmall),
                ),
            ]),
          ),
        ),
      ),
    ]);
  }

  static Widget _cell(Widget? lead, Widget text) => Padding(
        padding: const EdgeInsets.symmetric(vertical: Gap.half),
        child: lead == null
            ? text
            : Row(mainAxisSize: MainAxisSize.min, children: [lead, const SizedBox(width: Gap.x1), Flexible(child: text)]),
      );
}

/// A row that tints under the pointer.
class _HoverRow extends StatefulWidget {
  const _HoverRow({required this.child, this.onTap});
  final Widget child;
  final VoidCallback? onTap;

  @override
  State<_HoverRow> createState() => _HoverRowState();
}

class _HoverRowState extends State<_HoverRow> {
  bool _over = false;

  @override
  Widget build(BuildContext context) => MouseRegion(
        onEnter: (_) => setState(() => _over = true),
        onExit: (_) => setState(() => _over = false),
        child: AnimatedContainer(
          duration: Motion.of(context, Motion.hover),
          curve: Motion.curve,
          decoration: BoxDecoration(
            color: _over ? PortalColors.canvas : PortalColors.surface,
            border: const Border(bottom: BorderSide(color: PortalColors.line, width: 0.5)),
          ),
          child: widget.onTap == null ? widget.child : InkWell(onTap: widget.onTap, child: widget.child),
        ),
      );
}
