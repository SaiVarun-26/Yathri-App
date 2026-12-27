import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';

/// Shows one of several pages. A page is built the first time it is opened and
/// then kept, so going back to it is instant and finds it where it was left.
///
/// Pages out of sight are paused: their animations stop, and so do their
/// Riverpod listeners, which means that hidden pages work nothing out.
class LazyTabs extends StatefulWidget {
  const LazyTabs({super.key, required this.index, required this.children});
  final int index;
  final List<Widget> children;

  @override
  State<LazyTabs> createState() => _LazyTabsState();
}

class _LazyTabsState extends State<LazyTabs> {
  late final _opened = {widget.index};

  @override
  void didUpdateWidget(LazyTabs old) {
    super.didUpdateWidget(old);
    _opened.add(widget.index);
  }

  @override
  Widget build(BuildContext context) => Stack(fit: StackFit.expand, children: [
        for (var i = 0; i < widget.children.length; i++)
          if (_opened.contains(i))
            Offstage(
              key: ValueKey(i),
              offstage: i != widget.index,
              child: AnimatedOpacity(
                opacity: i == widget.index ? 1 : 0,
                duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : Motion.quick,
                child: TickerMode(enabled: i == widget.index, child: widget.children[i]),
              ),
            ),
      ]);
}
