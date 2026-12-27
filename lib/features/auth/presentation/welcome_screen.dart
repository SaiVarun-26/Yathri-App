import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/common_widgets.dart';
import '../domain/auth_repository.dart';
import '../providers/auth_providers.dart';
import 'sign_in.dart';

/// The first thing anyone sees, and where a session that has ended leads back
/// to.
class WelcomeScreen extends ConsumerWidget {
  const WelcomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    final ended = ref.watch(accountProvider.select((s) => s.value?.ended));
    final safe = MediaQuery.paddingOf(context);
    return Scaffold(
      backgroundColor: AppColors.surface,
      body: LayoutBuilder(
        builder: (context, box) => SingleChildScrollView(
          padding: EdgeInsets.only(top: safe.top, bottom: safe.bottom),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: box.maxHeight - safe.vertical),
            child: ReadableWidth(
              maxWidth: 460,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(Gaps.xl, Gaps.xl, Gaps.xl, Gaps.m),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      Text('FlowAtlas', style: text.titleLarge?.copyWith(color: AppColors.accent)),
                      const SizedBox(height: Gaps.l),
                      SizedBox(height: (box.maxHeight * 0.36).clamp(190, 330), child: const _Day()),
                    ]),
                    Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      const SizedBox(height: Gaps.xl),
                      Semantics(
                        header: true,
                        child: Text('Your journeys, written down for you', style: text.headlineLarge),
                      ),
                      const SizedBox(height: Gaps.m),
                      Text(
                        'FlowAtlas notices when you travel and keeps a diary of every trip. There is nothing to press.',
                        style: text.bodyLarge?.copyWith(color: AppColors.muted),
                      ),
                      const SizedBox(height: Gaps.xl),
                      if (ended != null) ...[
                        Container(
                          padding: const EdgeInsets.all(Gaps.m),
                          decoration: BoxDecoration(
                            color: AppColors.warningSoft,
                            borderRadius: BorderRadius.circular(Gaps.radiusSmall),
                          ),
                          child: Text(
                            switch (ended) {
                              SessionEnd.expired =>
                                'Your session has ended. Please sign in again. Your trips are still on this phone.',
                              SessionEnd.closed => 'This account is no longer active. Your trips are still on this phone.',
                            },
                            style: text.bodySmall?.copyWith(color: AppColors.warningText),
                          ),
                        ),
                        const SizedBox(height: Gaps.m),
                      ],
                      const GoogleSignInButton(),
                      const SizedBox(height: Gaps.xs),
                      TextButton(
                        style: TextButton.styleFrom(foregroundColor: AppColors.muted),
                        onPressed: ref.read(accountProvider.notifier).continueAsGuest,
                        child: const Text('Use without an account'),
                      ),
                      const SizedBox(height: Gaps.s),
                      Text(
                        'Signing in keeps your diary safe if you change phones. Routes never leave this phone, and your '
                        'name is never given to the Government.',
                        style: text.bodySmall,
                        textAlign: TextAlign.center,
                      ),
                    ]),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A day as FlowAtlas would write it down: three places and the way between
/// them. The line draws itself once.
class _Day extends StatefulWidget {
  const _Day();

  @override
  State<_Day> createState() => _DayState();
}

class _DayState extends State<_Day> with SingleTickerProviderStateMixin {
  late final _draw = AnimationController(vsync: this, duration: const Duration(milliseconds: 1800));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_draw.isAnimating || _draw.isCompleted) return;
    MediaQuery.disableAnimationsOf(context) ? _draw.value = 1 : _draw.forward();
  }

  @override
  void dispose() {
    _draw.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: RepaintBoundary(
          child: CustomPaint(
            painter: _DayPainter(
              CurvedAnimation(parent: _draw, curve: Curves.easeInOutCubic),
              Theme.of(context).textTheme.titleSmall!,
              Theme.of(context).textTheme.bodySmall!.copyWith(fontFeatures: AppTheme.figures),
            ),
          ),
        ),
      );
}

class _DayPainter extends CustomPainter {
  _DayPainter(this.progress, this.place, this.time) : super(repaint: progress);
  final Animation<double> progress;
  final TextStyle place;
  final TextStyle time;

  static const _stops = [
    (Offset(0.10, 0.12), 'Home', '8:42 am', 0.0),
    (Offset(0.56, 0.47), 'Work', '9:05 am', 0.5),
    (Offset(0.22, 0.90), 'Library', '6:20 pm', 1.0),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    Offset at(double x, double y) => Offset(size.width * x, size.height * y);

    // Quiet streets behind the route, running off the screen and fading out
    // above and below.
    final street = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [AppColors.well.withValues(alpha: 0), AppColors.well, AppColors.well, AppColors.well.withValues(alpha: 0)],
        stops: const [0, 0.18, 0.82, 1],
      ).createShader(Offset.zero & size)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 7
      ..strokeCap = StrokeCap.round;
    for (final (a, b) in const [
      (Offset(-0.3, 0.34), Offset(1.3, 0.02)),
      (Offset(-0.3, 0.75), Offset(1.3, 0.37)),
      (Offset(-0.3, 1.08), Offset(1.3, 0.76)),
      (Offset(0.31, 0), Offset(0.43, 1)),
      (Offset(0.81, 0), Offset(0.93, 1)),
    ]) {
      canvas.drawLine(at(a.dx, a.dy), at(b.dx, b.dy), street);
    }

    final route = Path()
      ..moveTo(at(0.10, 0.12).dx, at(0.10, 0.12).dy)
      ..cubicTo(at(0.16, 0.42).dx, at(0.16, 0.42).dy, at(0.48, 0.16).dx, at(0.48, 0.16).dy, at(0.56, 0.47).dx, at(0.56, 0.47).dy)
      ..cubicTo(at(0.62, 0.74).dx, at(0.62, 0.74).dy, at(0.20, 0.58).dx, at(0.20, 0.58).dy, at(0.22, 0.90).dx, at(0.22, 0.90).dy);
    final PathMetric metric = route.computeMetrics().single;
    final t = progress.value;
    canvas.drawPath(
      metric.extractPath(0, metric.length * t),
      Paint()
        ..color = AppColors.accent
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );

    for (var i = 0; i < _stops.length; i++) {
      final (where, name, hour, reached) = _stops[i];
      final shown = ((t - reached * 0.94) / 0.06).clamp(0.0, 1.0);
      if (shown == 0) continue;
      final o = at(where.dx, where.dy);
      canvas
        ..drawCircle(o, 10 * shown, Paint()..color = AppColors.surface)
        ..drawCircle(o, 7 * shown, Paint()..color = i == 0 ? AppColors.gold : AppColors.accent);
      final label = TextPainter(
        text: TextSpan(children: [
          TextSpan(text: '$name\n', style: place.copyWith(color: place.color?.withValues(alpha: shown))),
          TextSpan(text: hour, style: time.copyWith(color: time.color?.withValues(alpha: shown))),
        ]),
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: size.width * 0.4);
      label.paint(canvas, o + Offset(20, -label.height / 2));
      label.dispose();
    }
  }

  @override
  bool shouldRepaint(_DayPainter old) => old.place != place || old.time != time;
}
