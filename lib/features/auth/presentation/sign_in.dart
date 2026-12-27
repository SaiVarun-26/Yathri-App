import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/common_widgets.dart';
import '../../../core/widgets/sheet.dart';
import '../domain/auth_repository.dart';
import '../providers/auth_providers.dart';

/// "Continue with Google", with what went wrong underneath if something did.
class GoogleSignInButton extends ConsumerStatefulWidget {
  const GoogleSignInButton({super.key, this.onSignedIn});
  final VoidCallback? onSignedIn;

  @override
  ConsumerState<GoogleSignInButton> createState() => _GoogleSignInButtonState();
}

class _GoogleSignInButtonState extends ConsumerState<GoogleSignInButton> {
  bool _busy = false;
  String? _problem;

  Future<bool> _askToReplace() => confirmSheet(
        context,
        title: 'Remove the other person\'s trips?',
        message: 'This phone holds trips from another account. To keep the two apart, they are removed from this phone '
            'when you sign in. Their backup is not touched, but the routes drawn on the map exist only here and will '
            'be lost.',
        action: 'Remove and sign in',
        serious: true,
      );

  Future<void> _signIn() async {
    final account = ref.read(accountProvider.notifier);
    setState(() {
      _busy = true;
      _problem = null;
    });
    String? problem;
    try {
      final outcome = await account.signIn(mayReplace: () async => mounted && await _askToReplace());
      if (outcome == SignInOutcome.signedIn && mounted) widget.onSignedIn?.call();
    } on SignInFailure catch (e) {
      problem = e.message;
    } catch (e) {
      debugPrint('Sign-in failed: $e');
      problem = SignInFailure.failed.message;
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _problem = problem;
    });
  }

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        FilledButton(
          onPressed: _busy ? null : _signIn,
          child: BusyLabel('Continue with Google', busy: _busy),
        ),
        if (_problem case final problem?)
          Padding(
            padding: const EdgeInsets.only(top: Gaps.m),
            child: Semantics(
              liveRegion: true,
              child: Text(
                problem,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(color: AppColors.danger),
              ),
            ),
          ),
      ]);
}
