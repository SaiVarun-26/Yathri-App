import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/utils/local_clock.dart';
import '../../domain/officer.dart';
import '../../domain/portal_environment.dart';
import '../../domain/region_config.dart';
import '../../providers/admin_providers.dart';
import '../portal_theme.dart';

/// Who is signed in and what for. All of it comes from the account.
Map<String, String> _profile(Officer officer) => {
      'Officer': officer.name,
      'Government': officer.government,
      'Region': officer.region,
      'Country': officer.country,
      'Role': officer.roleName,
      'Environment': PortalEnvironment.current.label,
    };

/// How the region's dashboard writes its figures.
Map<String, String> _settings(RegionConfig region) => {
      'Time zone': '${region.clock.name} (${_offset(region.clock)})',
      'Units': region.units.label,
      'Currency': '${region.currency.code} (${region.currency.symbol})',
    };

String _offset(LocalClock clock) {
  final minutes = clock.utcOffset.inMinutes;
  final rest = minutes.abs() % 60;
  return 'UTC${minutes < 0 ? '−' : '+'}${minutes.abs() ~/ 60}${rest == 0 ? '' : ':${'$rest'.padLeft(2, '0')}'}';
}

/// The officer's profile in one line under the title bar, with [status] at the
/// other end where there is room for both.
class OfficerBar extends ConsumerWidget {
  const OfficerBar({super.key, this.status});
  final Widget? status;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final style = Theme.of(context).textTheme.bodySmall;
    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(
        color: PortalColors.surface,
        border: Border(bottom: BorderSide(color: PortalColors.line)),
      ),
      child: Row(children: [
        Expanded(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: Gap.x2, vertical: Gap.x1),
            child: Row(children: [
              for (final MapEntry(key: label, :value) in _profile(ref.watch(officerProvider)).entries)
                Padding(
                  padding: const EdgeInsets.only(right: Gap.x3),
                  child: Text.rich(TextSpan(children: [
                    TextSpan(text: '$label  '),
                    TextSpan(
                      text: value,
                      style: const TextStyle(color: PortalColors.ink, fontWeight: FontWeight.w500),
                    ),
                  ]), style: style),
                ),
            ]),
          ),
        ),
        if (status != null) Padding(padding: const EdgeInsets.symmetric(horizontal: Gap.x2), child: status),
      ]),
    );
  }
}

/// The profile again, with the region's settings and the way out.
class AccountMenu extends ConsumerWidget {
  const AccountMenu({super.key, required this.onSignOut});
  final VoidCallback onSignOut;

  @override
  Widget build(BuildContext context, WidgetRef ref) => PopupMenuButton<void>(
        tooltip: 'Account',
        position: PopupMenuPosition.under,
        icon: const Icon(Icons.account_circle_outlined, size: 20, color: PortalColors.ink),
        constraints: const BoxConstraints(minWidth: 280, maxWidth: 340),
        itemBuilder: (context) {
          final theme = Theme.of(context);
          return [
            PopupMenuItem(
              enabled: false,
              padding: const EdgeInsets.fromLTRB(Gap.x2, Gap.half, Gap.x2, Gap.x2),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                for (final MapEntry(key: label, :value) in {
                  ..._profile(ref.read(officerProvider)),
                  ..._settings(ref.read(regionProvider).config),
                }.entries)
                  Padding(
                    padding: const EdgeInsets.only(top: Gap.x1),
                    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Expanded(flex: 2, child: Text(label, style: theme.textTheme.bodySmall)),
                      Expanded(
                        flex: 3,
                        child: Text(
                          value,
                          style: theme.textTheme.bodySmall?.copyWith(color: PortalColors.ink, fontWeight: FontWeight.w500),
                        ),
                      ),
                    ]),
                  ),
              ]),
            ),
            const PopupMenuDivider(),
            PopupMenuItem(
              padding: const EdgeInsets.symmetric(horizontal: Gap.x2),
              onTap: onSignOut,
              child: const Text('Sign out'),
            ),
          ];
        },
      );
}
