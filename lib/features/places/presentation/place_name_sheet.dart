import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/sheet.dart';
import '../../trips/domain/zone.dart';
import '../providers/places_providers.dart';

const _quickNames = ['Home', 'College', 'Office', 'Shopping', 'Airport', 'Friends'];

/// Lets the user name a place. Naming a destination names every trip that
/// ends there, so "College" appears wherever that place does.
Future<void> showPlaceNameSheet(BuildContext context, WidgetRef ref, Zone zone) async {
  final namer = ref.read(placeNamerProvider);
  final places = ref.read(placesProvider.notifier);
  final named = namer.hasUserLabel(zone);
  final name = await showAppSheet<String>(
    context,
    title: 'Name this place',
    message: 'Every trip that starts or ends here will use it. Names stay on this phone.',
    builder: (_) => _NameForm(
      initial: named ? namer.name(zone) : '',
      hint: namer.suggestion(zone) ?? 'For example, College',
      canClear: named,
    ),
  );
  if (name != null) await places.rename(zone, name);
}

class _NameForm extends StatefulWidget {
  const _NameForm({required this.initial, required this.hint, required this.canClear});
  final String initial;
  final String hint;
  final bool canClear;

  @override
  State<_NameForm> createState() => _NameFormState();
}

class _NameFormState extends State<_NameForm> {
  late final _name = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _save([String? name]) => Navigator.pop(context, name ?? _name.text);

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        TextField(
          controller: _name,
          textCapitalization: TextCapitalization.words,
          textInputAction: TextInputAction.done,
          onSubmitted: _save,
          decoration: InputDecoration(hintText: widget.hint),
        ),
        const SizedBox(height: Gaps.m),
        Wrap(spacing: Gaps.s, runSpacing: Gaps.s, children: [
          for (final n in _quickNames) ActionChip(label: Text(n), onPressed: () => _save(n)),
        ]),
        const SizedBox(height: Gaps.xl),
        FilledButton(onPressed: _save, child: const Text('Save')),
        if (widget.canClear) TextButton(onPressed: () => _save(''), child: const Text('Clear name')),
      ]);
}
