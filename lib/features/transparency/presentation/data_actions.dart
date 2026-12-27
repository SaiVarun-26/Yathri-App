import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/panel.dart';
import '../../../core/widgets/sheet.dart';
import '../../auth/providers/auth_providers.dart';
import '../providers/transparency_providers.dart';

/// "Download my data" and "Delete my data", on the Privacy page and in
/// Settings.
class DataActions extends ConsumerStatefulWidget {
  const DataActions({super.key});

  @override
  ConsumerState<DataActions> createState() => _DataActionsState();
}

class _DataActionsState extends ConsumerState<DataActions> {
  bool _busy = false;

  Future<void> _run(Future<void> Function() action, {String? done, required String failed}) async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      await action();
      if (done != null) messenger.showSnackBar(SnackBar(content: Text(done)));
    } catch (_) {
      messenger.showSnackBar(SnackBar(content: Text(failed)));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _download() => _run(() async {
        final service = ref.read(privacyDataServiceProvider);
        final profile = await ref.read(userProfileProvider.future).catchError((_) => null);
        final file = await service.exportAll(profile: profile);
        await SharePlus.instance.share(ShareParams(files: [XFile(file.path)], text: 'My FlowAtlas data'));
      }, failed: 'Could not export your data. Please try again.');

  Future<void> _delete() async {
    final data = ref.read(personalDataProvider);
    final sure = await confirmSheet(
      context,
      title: 'Delete all my trips and data?',
      message: 'This erases your trips, place names, vehicle details, goals and activity log from this phone and from '
          'your private backup. It cannot be undone.\n\n'
          'Anonymous summaries already shared carry no ID, so they cannot be traced back to you or removed. Sharing '
          'will be switched off.',
      action: 'Delete everything',
      serious: true,
    );
    if (!sure || !mounted) return;
    await _run(data.eraseAll, done: 'Your data has been deleted.', failed: 'Could not delete everything. Please try again.');
  }

  @override
  Widget build(BuildContext context) => PanelList(inset: PanelRow.iconInset, children: [
        PanelRow(
          icon: Icons.download_rounded,
          title: 'Download my data',
          subtitle: 'Everything FlowAtlas knows about you, in one file',
          onTap: _busy ? null : _download,
        ),
        PanelRow(
          icon: Icons.delete_outline_rounded,
          title: 'Delete my trips and data',
          color: AppColors.danger,
          onTap: _busy ? null : _delete,
        ),
      ]);
}
