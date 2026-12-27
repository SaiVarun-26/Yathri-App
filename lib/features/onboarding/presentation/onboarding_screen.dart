import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/common_widgets.dart';
import '../../../core/widgets/panel.dart';
import '../../auth/domain/user_profile.dart';
import '../../auth/providers/auth_providers.dart';
import '../../fuel/domain/fuel_profile.dart';
import '../../fuel/presentation/vehicle_form.dart';
import '../../fuel/providers/fuel_providers.dart';
import '../../government/regions/regions.dart';
import '../../settings/providers/settings_providers.dart';
import '../../trips/providers/tracking_providers.dart';

/// Three short questions after the first sign-in: what may be shared, which
/// vehicle, and location.
class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  static const _steps = 3;
  final _pages = PageController();
  int _step = 0;
  bool _share = false;
  String? _country;
  FuelProfile _vehicle = const FuelProfile();
  bool _busy = false;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  Future<void> _finish({required bool detect}) async {
    setState(() => _busy = true);
    // Finishing swaps this screen out, after which `ref` is unusable. Resolve
    // everything before the first await.
    final settings = ref.read(settingsProvider.notifier);
    final tracking = ref.read(trackingProvider.notifier);
    final fuel = ref.read(fuelProfileProvider.notifier);
    final account = ref.read(accountProvider.notifier);
    final country = _country;

    await fuel.save(_vehicle);
    if (country != null) account.setCountry(country).ignore();
    await settings.completeOnboarding(share: _share);
    // Permission prompts come after the user has seen what they are agreeing to.
    if (detect) await tracking.enable();
  }

  void _go(int step) {
    HapticFeedback.selectionClick();
    FocusScope.of(context).unfocus();
    setState(() => _step = step);
    MediaQuery.disableAnimationsOf(context)
        ? _pages.jumpToPage(step)
        : _pages.animateToPage(step, duration: const Duration(milliseconds: 350), curve: Motion.curve);
  }

  @override
  Widget build(BuildContext context) {
    final last = _step == _steps - 1;
    final named = ref.watch(currentAccountProvider.select((a) => a != null && !a.isGuest));
    final known = ref.watch(userProfileProvider).value?.country;

    return PopScope(
      canPop: _step == 0,
      onPopInvokedWithResult: (left, _) {
        if (!left && !_busy) _go(_step - 1);
      },
      child: Scaffold(
        backgroundColor: AppColors.surface,
        body: SafeArea(
          child: ReadableWidth(
            maxWidth: 520,
            child: Column(children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(Gaps.s, Gaps.s, Gaps.page, 0),
                child: Row(children: [
                  // Holds its place on the first step, so nothing shifts.
                  Visibility.maintain(
                    visible: _step > 0,
                    child: IconButton(
                      tooltip: 'Back',
                      icon: const Icon(Icons.arrow_back_rounded),
                      onPressed: _step == 0 || _busy ? null : () => _go(_step - 1),
                    ),
                  ),
                  const SizedBox(width: Gaps.s),
                  Expanded(
                    child: Semantics(
                      label: 'Step ${_step + 1} of $_steps',
                      child: Row(children: [
                        for (var i = 0; i < _steps; i++) ...[
                          if (i > 0) const SizedBox(width: 6),
                          Expanded(
                            child: AnimatedContainer(
                              duration: Motion.normal,
                              height: 4,
                              decoration: BoxDecoration(
                                color: i <= _step ? AppColors.accent : AppColors.well,
                                borderRadius: BorderRadius.circular(2),
                              ),
                            ),
                          ),
                        ],
                      ]),
                    ),
                  ),
                ]),
              ),
              Expanded(
                child: PageView(
                  controller: _pages,
                  physics: const NeverScrollableScrollPhysics(),
                  children: [
                    _Sharing(
                      share: _share,
                      onShare: (v) => setState(() => _share = v),
                      // Only an account has somewhere to keep it.
                      country: named ? _country ?? known ?? Countries.suggestion() : null,
                      onCountry: (c) => setState(() => _country = c),
                    ),
                    _Vehicle(onChanged: (p) => _vehicle = p),
                    const _Location(),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(Gaps.page, Gaps.m, Gaps.page, Gaps.l),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  FilledButton(
                    onPressed: _busy
                        ? null
                        : last
                            ? () => _finish(detect: true)
                            : () => _go(_step + 1),
                    child: BusyLabel(last ? 'Allow location' : 'Continue', busy: _busy),
                  ),
                  if (last) TextButton(onPressed: _busy ? null : () => _finish(detect: false), child: const Text('Not now')),
                ]),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

class _Step extends StatelessWidget {
  const _Step({required this.title, required this.intro, required this.children});
  final String title;
  final String intro;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return ListView(
      primary: false,
      padding: const EdgeInsets.fromLTRB(Gaps.page, Gaps.xl, Gaps.page, Gaps.l),
      children: [
        Semantics(header: true, child: Text(title, style: text.headlineLarge)),
        const SizedBox(height: Gaps.m),
        Text(intro, style: text.bodyLarge?.copyWith(color: AppColors.muted)),
        const SizedBox(height: Gaps.xl),
        ...children,
      ],
    );
  }
}

class _Sharing extends StatelessWidget {
  const _Sharing({required this.share, required this.onShare, required this.country, required this.onCountry});
  final bool share;
  final ValueChanged<bool> onShare;

  /// Null when it is not asked for.
  final String? country;
  final ValueChanged<String> onCountry;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return _Step(
      title: 'Private by design',
      intro: 'Your routes and exact places stay on this phone, always. You can choose to help plan better roads and '
          'transport with anonymous summaries.',
      children: [
        PanelList(children: [
          SwitchRow(
            title: 'Share anonymous summaries',
            subtitle: 'Off unless you turn it on. You can change this any time.',
            value: share,
            onChanged: onShare,
          ),
        ]),
        const SizedBox(height: Gaps.xl),
        Text('What a summary contains', style: text.titleMedium),
        const SizedBox(height: Gaps.s),
        for (final fact in const [
          'Start and end area, about 1 km wide',
          'How you travelled',
          'Distance and duration, rounded',
          'Date and hour, never the exact time',
        ])
          _Point(Icons.check_rounded, fact),
        const SizedBox(height: Gaps.l),
        Text('What it never contains', style: text.titleMedium),
        const SizedBox(height: Gaps.s),
        for (final fact in const ['Your name, email or any ID', 'Your route or exact location'])
          _Point(Icons.close_rounded, fact),
        const SizedBox(height: Gaps.l),
        Text(
          'Each summary goes only to the government of the region you travelled in: ${Regions.names}. Trips anywhere '
          'else are not sent.',
          style: text.bodySmall,
        ),
        if (country case final country?) ...[
          const SizedBox(height: Gaps.xl),
          Text('Your country', style: text.titleMedium),
          const SizedBox(height: Gaps.m),
          Wrap(spacing: Gaps.s, runSpacing: Gaps.s, children: [
            for (final MapEntry(key: code, value: name) in Countries.names.entries)
              ChoiceChip(label: Text(name), selected: code == country, onSelected: (_) => onCountry(code)),
          ]),
        ],
      ],
    );
  }
}

class _Point extends StatelessWidget {
  const _Point(this.icon, this.text);
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icon, size: 20, color: icon == Icons.close_rounded ? AppColors.muted : AppColors.accent),
          const SizedBox(width: Gaps.m),
          Expanded(child: Text(text, style: Theme.of(context).textTheme.bodyMedium)),
        ]),
      );
}

/// Asks about the user's vehicle so fuel cost is worked out from their own
/// mileage and the current fuel price.
class _Vehicle extends ConsumerWidget {
  const _Vehicle({required this.onChanged});
  final ValueChanged<FuelProfile> onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) => _Step(
        title: 'Your vehicle',
        intro: 'FlowAtlas works out what each trip costs in fuel: distance ÷ mileage × price. The usual figures are '
            'filled in, and you can change them later in Settings.',
        children: [VehicleForm(initial: ref.read(fuelProfileValueProvider), onChanged: onChanged)],
      );
}

/// Google Play requires the first paragraph, in these words, on its own screen
/// right before Android asks for the permission.
class _Location extends StatelessWidget {
  const _Location();

  @override
  Widget build(BuildContext context) => const _Step(
        title: 'Location, even when closed',
        intro: 'FlowAtlas collects location data to notice your trips, record them in your diary and show them on a map, '
            'even when the app is closed or not in use.',
        children: [
          PanelList(inset: PanelRow.iconInset, children: [
            PanelRow(
              icon: Icons.my_location_rounded,
              title: 'Location',
              subtitle: 'Choose "Allow all the time", so trips are noticed while your phone is in your pocket.',
            ),
            PanelRow(
              icon: Icons.notifications_none_rounded,
              title: 'Notifications',
              subtitle: 'Android shows a small one while detection is on.',
            ),
            PanelRow(
              icon: Icons.battery_charging_full_rounded,
              title: 'Battery',
              subtitle: 'Lets detection keep running. It uses little power while you are not travelling.',
            ),
          ]),
          SizedBox(height: Gaps.l),
          Text('Your exact location stays on this phone.'),
        ],
      );
}
