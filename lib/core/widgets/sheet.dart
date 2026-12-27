import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

/// The app's one kind of bottom sheet: a title, its content, and buttons that
/// stay in reach above the keyboard.
Future<T?> showAppSheet<T>(
  BuildContext context, {
  required String title,
  String? message,
  required WidgetBuilder builder,
  List<Widget> Function(BuildContext context)? actions,
}) =>
    showModalBottomSheet<T>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      constraints: const BoxConstraints(maxWidth: 560),
      builder: (context) {
        final text = Theme.of(context).textTheme;
        final buttons = actions?.call(context) ?? const <Widget>[];
        return Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Flexible(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(Gaps.page, 0, Gaps.page, Gaps.l),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      Semantics(header: true, child: Text(title, style: text.headlineSmall)),
                      if (message != null) ...[
                        const SizedBox(height: Gaps.s),
                        Text(message, style: text.bodyMedium?.copyWith(color: AppColors.muted)),
                      ],
                      const SizedBox(height: Gaps.l),
                      builder(context),
                    ]),
                  ),
                ),
                if (buttons.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(Gaps.page, 0, Gaps.page, Gaps.l),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      for (var i = 0; i < buttons.length; i++) ...[
                        if (i > 0) const SizedBox(height: Gaps.s),
                        buttons[i],
                      ],
                    ]),
                  ),
              ],
            ),
          ),
        );
      },
    );

/// Asks before doing something. True only when the person agrees.
Future<bool> confirmSheet(
  BuildContext context, {
  required String title,
  required String message,
  required String action,
  String cancel = 'Cancel',
  bool serious = false,
}) async =>
    await showAppSheet<bool>(
      context,
      title: title,
      message: message,
      builder: (_) => const SizedBox.shrink(),
      actions: (context) => [
        FilledButton(
          style: serious ? FilledButton.styleFrom(backgroundColor: AppColors.danger) : null,
          onPressed: () => Navigator.pop(context, true),
          child: Text(action),
        ),
        OutlinedButton(onPressed: () => Navigator.pop(context, false), child: Text(cancel)),
      ],
    ) ??
    false;
