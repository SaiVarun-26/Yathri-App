import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../alerts/domain/local_alert.dart';
import '../domain/officer.dart';
import '../providers/admin_providers.dart';
import 'portal_theme.dart';
import 'widgets/portal_widgets.dart';

/// Post and withdraw the public notices that appear on the Home screen of
/// citizens in the region: road closures, weather, construction, festivals.
class AdvisoriesPage extends ConsumerWidget {
  const AdvisoriesPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final alerts = ref.watch(advisoriesProvider);
    final now = DateTime.now();
    final active = (alerts.value ?? const <LocalAlert>[]).where((a) => a.isActive(now)).toList();

    final list = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text('Showing to citizens now', style: theme.textTheme.titleMedium),
      const SizedBox(height: 8),
      if (alerts.hasError)
        PortalPanel(child: Text('Could not load advisories. Check your connection.', style: theme.textTheme.bodyMedium))
      else if (!alerts.hasValue)
        PortalPanel(child: Text('Loading advisories…', style: theme.textTheme.bodyMedium))
      else if (active.isEmpty)
        PortalPanel(child: Text('No advisories are active.', style: theme.textTheme.bodyMedium))
      else
        for (final a in active) ...[_ActiveAdvisory(alert: a), const SizedBox(height: 8)],
    ]);

    final writes = ref.watch(officerProvider).can(Permission.advisoriesWrite);
    return LayoutBuilder(builder: (context, box) {
      final wide = writes && box.maxWidth >= 860;
      final side = box.maxWidth > 1180 ? (box.maxWidth - 1140) / 2 : 20.0;
      return SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(side, 20, side, 32),
        child: wide
            ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Expanded(child: _Composer()),
                const SizedBox(width: 24),
                Expanded(child: list),
              ])
            : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                if (writes) ...const [_Composer(), SizedBox(height: 24)],
                list,
                if (!writes)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Text('Your account can read notices but not publish them.', style: theme.textTheme.bodySmall),
                  ),
              ]),
      );
    });
  }
}

class _Composer extends ConsumerStatefulWidget {
  const _Composer();

  @override
  ConsumerState<_Composer> createState() => _ComposerState();
}

class _ComposerState extends ConsumerState<_Composer> {
  static const _durations = {
    '6 hours': Duration(hours: 6),
    '1 day': Duration(days: 1),
    '3 days': Duration(days: 3),
    '1 week': Duration(days: 7),
  };

  final _form = GlobalKey<FormState>();
  final _title = TextEditingController();
  final _message = TextEditingController();
  AlertType _type = AlertType.roadClosure;
  String _duration = '1 day';
  bool _busy = false;

  @override
  void dispose() {
    _title.dispose();
    _message.dispose();
    super.dispose();
  }

  Future<void> _publish(AlertsPublisher publisher) async {
    if (!_form.currentState!.validate()) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Publish this advisory?'),
        content: Text('"${_title.text.trim()}" will appear on the Home screen of citizens in ${ref.read(regionProvider).name} for $_duration.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Publish')),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      await publisher.publish(
        type: _type,
        title: _title.text.trim(),
        message: _message.text.trim(),
        expiresAt: DateTime.now().add(_durations[_duration]!),
      );
      if (mounted) {
        _title.clear();
        _message.clear();
      }
      messenger.showSnackBar(const SnackBar(content: Text('Advisory published.')));
    } catch (_) {
      messenger.showSnackBar(const SnackBar(
        content: Text('Could not publish. Check your connection and that this account still has access.'),
      ));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final publisher = ref.watch(advisoriesPublisherProvider);
    return Form(
      key: _form,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('New advisory', style: theme.textTheme.titleMedium),
        const SizedBox(height: 8),
        PortalPanel(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            DropdownButtonFormField<AlertType>(
              initialValue: _type,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Type'),
              items: [for (final t in AlertType.values) DropdownMenuItem(value: t, child: Text(t.label))],
              onChanged: (t) => setState(() => _type = t ?? _type),
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _title,
              maxLength: 80,
              decoration: InputDecoration(
                labelText: 'Title',
                hintText: ref.watch(regionProvider).config.advisoryExample,
              ),
              validator: (v) => (v ?? '').trim().isEmpty ? 'Enter a title' : null,
            ),
            const SizedBox(height: 6),
            TextFormField(
              controller: _message,
              maxLength: 300,
              minLines: 3,
              maxLines: 6,
              decoration: const InputDecoration(labelText: 'Message', alignLabelWithHint: true),
              validator: (v) => (v ?? '').trim().isEmpty ? 'Enter a message' : null,
            ),
            const SizedBox(height: 6),
            DropdownButtonFormField<String>(
              initialValue: _duration,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Show for'),
              items: [for (final d in _durations.keys) DropdownMenuItem(value: d, child: Text(d))],
              onChanged: (d) => setState(() => _duration = d ?? _duration),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _busy || publisher == null ? null : () => _publish(publisher),
              child: Text(_busy ? 'Publishing…' : 'Publish'),
            ),
            if (publisher == null)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Text('Publishing is off while viewing sample data.', style: theme.textTheme.bodySmall),
              ),
          ]),
        ),
      ]),
    );
  }
}

class _ActiveAdvisory extends ConsumerWidget {
  const _ActiveAdvisory({required this.alert});
  final LocalAlert alert;

  Future<void> _withdraw(BuildContext context, AlertsPublisher publisher) async {
    final messenger = ScaffoldMessenger.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Withdraw this advisory?'),
        content: Text('"${alert.title}" will disappear from citizens\' Home screens.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Withdraw')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await publisher.withdraw(alert.id);
    } catch (_) {
      messenger.showSnackBar(const SnackBar(content: Text('Could not withdraw. Please try again.')));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final publisher = ref.watch(advisoriesPublisherProvider);
    final until = alert.expiresAt;
    return PortalPanel(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: Text(alert.title, style: theme.textTheme.titleMedium)),
          if (publisher != null)
            TextButton(onPressed: () => _withdraw(context, publisher), child: const Text('Withdraw')),
        ]),
        Text(alert.message, style: theme.textTheme.bodyMedium),
        const SizedBox(height: 6),
        Text(
          [
            alert.type.label,
            if (until != null) 'until ${DateFormat('d MMM, h:mm a').format(until)}',
          ].join(', '),
          style: theme.textTheme.bodySmall?.copyWith(color: PortalColors.inkMuted),
        ),
      ]),
    );
  }
}
