import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../domain/account.dart';

/// The person's photo, their initials, or a plain figure for a guest.
class AccountAvatar extends StatelessWidget {
  const AccountAvatar(this.account, {super.key, this.size = 36});
  final Account? account;
  final double size;

  @override
  Widget build(BuildContext context) {
    final account = this.account;
    final photo = account?.photoUrl;
    final initials = account?.initials ?? '';
    final fallback = Center(
      child: initials.isEmpty
          ? Icon(Icons.person_outline_rounded, size: size * 0.58, color: AppColors.muted)
          : Text(
              initials,
              textScaler: TextScaler.noScaling,
              style: Theme.of(context).textTheme.labelLarge?.copyWith(fontSize: size * 0.38, color: AppColors.accentDeep),
            ),
    );
    return Container(
      width: size,
      height: size,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: initials.isEmpty ? AppColors.well : AppColors.accentSoft,
      ),
      child: photo == null
          ? fallback
          : Image.network(
              photo,
              fit: BoxFit.cover,
              cacheWidth: (size * MediaQuery.devicePixelRatioOf(context)).round(),
              excludeFromSemantics: true,
              frameBuilder: (_, child, frame, _) => frame == null ? fallback : child,
              errorBuilder: (_, _, _) => fallback,
            ),
    );
  }
}
