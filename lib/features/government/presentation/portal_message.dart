import 'package:flutter/material.dart';

/// Centred card used for sign-in and every "cannot continue" state.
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
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 400),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Text('FlowAtlas Government Portal', style: theme.textTheme.bodySmall),
                    const SizedBox(height: 4),
                    Text(title, style: theme.textTheme.headlineMedium),
                    if (message != null) ...[
                      const SizedBox(height: 10),
                      Text(message!, style: theme.textTheme.bodyMedium),
                    ],
                    ...children,
                    for (final a in actions) ...[const SizedBox(height: 12), a],
                  ]),
                ),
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
  Widget build(BuildContext context) => const Scaffold(body: Center(child: CircularProgressIndicator()));
}
