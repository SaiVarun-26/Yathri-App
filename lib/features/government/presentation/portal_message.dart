import 'package:flutter/material.dart';

import 'portal_theme.dart';
import 'widgets/portal_widgets.dart';

/// Centred panel used for sign-in and every "cannot continue" state.
class PortalMessage extends StatelessWidget {
  const PortalMessage({super.key, required this.title, this.message, this.children = const [], this.actions = const []});
  final String title;
  final String? message;
  final List<Widget> children;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(Gap.x2),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 384),
              child: Reveal(
                child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Text('FlowAtlas Government Portal', style: theme.textTheme.titleMedium),
                  const SizedBox(height: Gap.x2),
                  PortalPanel(
                    padding: const EdgeInsets.all(Gap.x3),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      Text(title, style: theme.textTheme.headlineMedium),
                      if (message != null) ...[
                        const SizedBox(height: Gap.x1),
                        Text(message!, style: theme.textTheme.bodyMedium),
                      ],
                      ...children,
                      const SizedBox(height: Gap.x1),
                      for (final a in actions) ...[const SizedBox(height: Gap.x1), a],
                    ]),
                  ),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class PortalLoading extends StatelessWidget {
  const PortalLoading({super.key});

  @override
  Widget build(BuildContext context) => const Scaffold(body: Center(child: PortalLoader()));
}
