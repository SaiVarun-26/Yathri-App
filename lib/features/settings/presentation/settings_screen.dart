import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/common_widgets.dart';
import '../../../core/widgets/panel.dart';
import '../../../core/widgets/sheet.dart';
import '../../auth/domain/account.dart';
import '../../auth/domain/auth_repository.dart';
import '../../auth/domain/user_profile.dart';
import '../../auth/presentation/account_avatar.dart';
import '../../auth/presentation/sign_in.dart';
import '../../auth/providers/auth_providers.dart';
import '../../fuel/presentation/vehicle_sheet.dart';
import '../../fuel/providers/fuel_providers.dart';
import '../../reports/presentation/report_screen.dart';
import '../../transparency/presentation/data_actions.dart';
import '../../trips/presentation/tracking_problem.dart';
import '../../trips/providers/tracking_providers.dart';
import '../providers/settings_providers.dart';

/// Everything that can be changed, in one place.
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Signing out or deleting the account swaps the page underneath.
    ref.listen(currentAccountProvider, (_, account) {
      if (account == null) Navigator.of(context).popUntil((route) => route.isFirst);
    });
    final account = ref.watch(currentAccountProvider);
    final vehicle = ref.watch(fuelProfileValueProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ReadableWidth(
        child: ListView(
          padding: EdgeInsets.fromLTRB(Gaps.page, Gaps.s, Gaps.page, MediaQuery.paddingOf(context).bottom + Gaps.xxl),
          children: [
            if (account == null || account.isGuest) const _Guest() else _Profile(account: account),
            const SectionHeader('Trips'),
            PanelList(inset: PanelRow.iconInset, children: [
              const DetectionSwitch(icon: Icons.sensors_rounded),
              PanelRow(
                icon: Icons.directions_car_outlined,
                title: 'Vehicle and fuel',
                subtitle: vehicle.summary,
                onTap: () => showVehicleSheet(context, ref),
              ),
              PanelRow(
                icon: Icons.auto_stories_outlined,
                title: 'Monthly and yearly reports',
                onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const ReportScreen())),
              ),
            ]),
            const SectionHeader('Privacy'),
            const PanelList(inset: PanelRow.iconInset, children: [SharingSwitch(icon: Icons.shield_outlined)]),
            const Padding(
              padding: EdgeInsets.only(top: Gaps.s),
              child: _Small('The Privacy page lists everything that has ever been shared.'),
            ),
            const SectionHeader('Your data'),
            const DataActions(),
            const SectionHeader('About'),
            PanelList(inset: PanelRow.iconInset, children: [
              const PanelRow(
                icon: Icons.map_outlined,
                title: 'Maps',
                subtitle: '© OpenStreetMap contributors',
              ),
              PanelRow(
                icon: Icons.description_outlined,
                title: 'Open source licences',
                onTap: () => showLicensePage(context: context, applicationName: 'FlowAtlas'),
              ),
            ]),
            if (account != null && !account.isGuest) ...[const SizedBox(height: Gaps.xxl), const _LeaveActions()],
          ],
        ),
      ),
    );
  }
}

class _Small extends StatelessWidget {
  const _Small(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Text(text, style: Theme.of(context).textTheme.bodySmall);
}

class _Guest extends StatelessWidget {
  const _Guest();

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Panel(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('You are using FlowAtlas without an account', style: text.titleMedium),
        const SizedBox(height: Gaps.xs),
        Text(
          'Sign in to keep your diary when you change phones. The trips you already have come with you.',
          style: text.bodyMedium?.copyWith(color: AppColors.muted),
        ),
        const SizedBox(height: Gaps.l),
        const GoogleSignInButton(),
      ]),
    );
  }
}

class _Profile extends ConsumerWidget {
  const _Profile({required this.account});
  final Account account;

  Future<void> _chooseCountry(BuildContext context, WidgetRef ref, String current) async {
    final accounts = ref.read(accountProvider.notifier);
    final chosen = await showAppSheet<String>(
      context,
      title: 'Your country',
      builder: (context) => PanelList(children: [
        for (final MapEntry(key: code, value: name) in Countries.names.entries)
          PanelRow(
            title: name,
            chevron: false,
            trailing: code == current ? const Icon(Icons.check_rounded, size: 20, color: AppColors.accent) : null,
            onTap: () => Navigator.pop(context, code),
          ),
      ]),
    );
    if (chosen != null && chosen != current) await accounts.setCountry(chosen);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    final profile = ref.watch(userProfileProvider).value;
    return PanelList(children: [
      Padding(
        padding: const EdgeInsets.all(Gaps.l),
        child: Row(children: [
          AccountAvatar(account, size: 52),
          const SizedBox(width: Gaps.l),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(account.name.isEmpty ? account.email : account.name, style: text.titleLarge),
              if (account.name.isNotEmpty) Text(account.email, style: text.bodySmall),
            ]),
          ),
        ]),
      ),
      if (profile != null) ...[
        PanelRow(
          title: 'Country',
          value: Countries.nameOf(profile.country),
          onTap: () => _chooseCountry(context, ref, profile.country),
        ),
        PanelRow(title: 'With FlowAtlas since', value: DateFormat('d MMM y').format(profile.createdAt)),
      ],
    ]);
  }
}

class _LeaveActions extends ConsumerStatefulWidget {
  const _LeaveActions();

  @override
  ConsumerState<_LeaveActions> createState() => _LeaveActionsState();
}

class _LeaveActionsState extends ConsumerState<_LeaveActions> {
  bool _busy = false;

  Future<void> _signOut() async {
    final accounts = ref.read(accountProvider.notifier);
    final sure = await confirmSheet(
      context,
      title: 'Sign out?',
      message: 'Trip detection stops until you sign in again. Your trips stay on this phone.',
      action: 'Sign out',
    );
    if (sure) await accounts.signOut();
  }

  Future<void> _delete() async {
    final accounts = ref.read(accountProvider.notifier);
    final messenger = ScaffoldMessenger.of(context);
    final sure = await confirmSheet(
      context,
      title: 'Delete your account?',
      message: 'This deletes your profile, your trips and their backup, for good. Google will ask you to confirm that '
          'it is you.\n\n'
          'Anonymous summaries already shared carry no ID, so they cannot be traced back to you or removed.',
      action: 'Delete account',
      serious: true,
    );
    if (!sure || !mounted) return;
    setState(() => _busy = true);
    String? problem;
    try {
      if (await accounts.deleteAccount()) {
        messenger.showSnackBar(const SnackBar(content: Text('Your account has been deleted.')));
      }
    } on SignInFailure catch (e) {
      problem = e.message;
    } catch (e) {
      debugPrint('Account not deleted: $e');
      problem = 'Your account could not be deleted. Check your connection and try again.';
    }
    if (problem != null) messenger.showSnackBar(SnackBar(content: Text(problem)));
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        OutlinedButton(onPressed: _busy ? null : _signOut, child: const Text('Sign out')),
        const SizedBox(height: Gaps.s),
        TextButton(
          style: TextButton.styleFrom(foregroundColor: AppColors.danger),
          onPressed: _busy ? null : _delete,
          child: BusyLabel('Delete account', busy: _busy),
        ),
      ]);
}

/// Automatic trip detection. Says what is in the way when it cannot start.
class DetectionSwitch extends ConsumerWidget {
  const DetectionSwitch({super.key, this.icon});
  final IconData? icon;

  Future<void> _change(BuildContext context, WidgetRef ref, bool on) async {
    HapticFeedback.selectionClick();
    final tracking = ref.read(trackingProvider.notifier);
    if (!on) return tracking.disable();
    final messenger = ScaffoldMessenger.of(context);
    final service = ref.read(trackingServiceProvider);
    final problem = TrackingProblem.of(await tracking.enable(), () => service);
    if (problem == null) return;
    final open = problem.open;
    messenger.showSnackBar(SnackBar(
      content: Text(problem.message),
      action: open == null ? null : SnackBarAction(label: problem.button, onPressed: open),
    ));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) => SwitchRow(
        icon: icon,
        title: 'Automatic trip detection',
        subtitle: 'Works in the background, even with the screen off',
        value: ref.watch(trackingProvider.select((t) => t.serviceRunning)),
        onChanged: (on) => _change(context, ref, on),
      );
}

/// The choice to share anonymous summaries.
class SharingSwitch extends ConsumerWidget {
  const SharingSwitch({super.key, this.icon});
  final IconData? icon;

  @override
  Widget build(BuildContext context, WidgetRef ref) => SwitchRow(
        icon: icon,
        title: 'Share anonymous summaries',
        subtitle: 'Helps plan roads and transport. Turn it off any time.',
        value: ref.watch(settingsProvider.select((s) => s.value?.shareAnonymously ?? false)),
        onChanged: (on) {
          HapticFeedback.selectionClick();
          ref.read(settingsProvider.notifier).setSharing(on);
        },
      );
}
