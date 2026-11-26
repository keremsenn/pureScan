import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:pure_scan/core/constants/app_constants.dart';
import 'package:pure_scan/core/theme/app_theme.dart';
import 'package:pure_scan/shared/providers/settings_provider.dart';
import 'package:pure_scan/shared/widgets/redaction_mark.dart';

class SplashScreen extends ConsumerStatefulWidget {
  const SplashScreen({super.key});

  static const Duration duration = Duration(milliseconds: 1900);

  @override
  ConsumerState<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends ConsumerState<SplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: SplashScreen.duration,
  );
  bool _left = false;

  @override
  void initState() {
    super.initState();
    _controller.addStatusListener((status) {
      if (status == AnimationStatus.completed) _leave();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (MediaQuery.of(context).disableAnimations) {
        _controller.value = 1;
        _leave();
      } else {
        _controller.forward();
      }
    });
  }

  void _leave() {
    if (_left || !mounted) return;
    _left = true;
    final seen = ref.read(settingsProvider).onboardingSeen;
    context.go(seen ? '/' : '/welcome');
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Animation<double> _interval(double begin, double end) => CurvedAnimation(
    parent: _controller,
    curve: Interval(begin, end, curve: Curves.easeOutCubic),
  );

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final sheetIn = _interval(0, 0.3);
    final bars = [
      _interval(0.3, 0.48),
      _interval(0.42, 0.6),
      _interval(0.54, 0.72),
    ];
    final titleIn = _interval(0.66, 0.9);

    return Scaffold(
      body: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _leave,
        child: Center(
          child: AnimatedBuilder(
            animation: _controller,
            builder: (context, _) => Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Opacity(
                  opacity: sheetIn.value,
                  child: Transform.translate(
                    offset: Offset(0, 16 * (1 - sheetIn.value)),
                    child: _AnimatedSheet(
                      progress: [for (final b in bars) b.value],
                    ),
                  ),
                ),
                const SizedBox(height: AppSpace.xl),
                Opacity(
                  opacity: titleIn.value,
                  child: Transform.translate(
                    offset: Offset(0, 8 * (1 - titleIn.value)),
                    child: Column(
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const RedactionMark(
                              width: 22,
                              height: 10,
                              color: AppTheme.accent,
                            ),
                            const SizedBox(width: AppSpace.xs),
                            Text(
                              AppConstants.appName,
                              style: text.headlineSmall,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _AnimatedSheet extends StatelessWidget {
  final List<double> progress;

  const _AnimatedSheet({required this.progress});

  static const double _width = 132;
  static const Color _rule = Color(0xFFDCDCD8);

  @override
  Widget build(BuildContext context) {
    Widget line(double fraction, {int? bar, double barWidth = 44}) {
      final full = _width - 32;
      return Padding(
        padding: const EdgeInsets.only(bottom: 9),
        child: Row(
          children: [
            Container(
              width: full * fraction,
              height: 5,
              decoration: BoxDecoration(
                color: _rule,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            if (bar != null) ...[
              const SizedBox(width: 5),
              SizedBox(
                width: barWidth,
                height: 9,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: FractionallySizedBox(
                    widthFactor: progress[bar],
                    child: const RedactionMark(
                      width: double.infinity,
                      height: 9,
                      color: AppTheme.redaction,
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      );
    }

    return ExcludeSemantics(
      child: Container(
        width: _width,
        padding: const EdgeInsets.fromLTRB(16, 18, 16, 10),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(6),
          boxShadow: const [
            BoxShadow(
              color: Color(0x66000000),
              blurRadius: 24,
              offset: Offset(0, 12),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 56,
              height: 7,
              margin: const EdgeInsets.only(bottom: 14),
              decoration: BoxDecoration(
                color: const Color(0xFFA9A9A4),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            line(1),
            line(0.3, bar: 0),
            line(0.85),
            line(0.55, bar: 1, barWidth: 36),
            line(0.9),
            line(0.2, bar: 2, barWidth: 52),
            line(0.7),
          ],
        ),
      ),
    );
  }
}
