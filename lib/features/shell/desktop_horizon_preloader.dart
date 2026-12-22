import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../core/theme/asb_tokens.dart';

/// Desktop-only "افقِ اسب" launch preloader for Windows & macOS.
///
/// Renders the official cream/charcoal surface with centered Asb emblem and
/// wordmark, sweeps a subtle ochre horizon line underneath, then gently fades
/// away once per cold launch.
class AsbDesktopHorizonPreloader extends StatefulWidget {
  const AsbDesktopHorizonPreloader({
    super.key,
    this.forceShowForTest = false,
  });

  /// Plays once per cold process launch.
  static bool hasPlayed = false;

  final bool forceShowForTest;

  @override
  State<AsbDesktopHorizonPreloader> createState() =>
      _AsbDesktopHorizonPreloaderState();
}

class _AsbDesktopHorizonPreloaderState extends State<AsbDesktopHorizonPreloader>
    with SingleTickerProviderStateMixin {
  static const Duration _kTotalDuration = Duration(milliseconds: 920);

  late final AnimationController _ctrl;
  bool _initialized = false;
  bool _dismissed = false;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: _kTotalDuration,
    )..addStatusListener((status) {
        if (status == AnimationStatus.completed && mounted) {
          setState(() => _dismissed = true);
        }
      });
  }

  bool _isWidgetTestBinding() {
    return WidgetsBinding.instance.runtimeType.toString().contains('Test');
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialized) return;
    _initialized = true;

    final skipForTest = !widget.forceShowForTest && _isWidgetTestBinding();
    final alreadyPlayed =
        !widget.forceShowForTest && AsbDesktopHorizonPreloader.hasPlayed;
    if (skipForTest ||
        alreadyPlayed ||
        MediaQuery.disableAnimationsOf(context)) {
      _dismissed = true;
      return;
    }

    if (!widget.forceShowForTest) {
      AsbDesktopHorizonPreloader.hasPlayed = true;
    }
    _ctrl.forward();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_dismissed) return const SizedBox.shrink();

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? AsbColors.darkBody : AsbColors.lightBody;
    final logoColor = isDark ? AsbColors.brandCream : AsbColors.charcoalMain;

    return AnimatedBuilder(
      animation: _ctrl,
      builder: (context, _) {
        final t = _ctrl.value;
        final sweepT = Curves.easeOutCubic.transform(
          (t / 0.58).clamp(0.0, 1.0),
        );
        final fadeOutT = Curves.easeOut.transform(
          ((t - 0.72) / 0.28).clamp(0.0, 1.0),
        );
        final curtainOpacity = 1.0 - fadeOutT;
        final lockupOpacity = 0.85 + (0.15 * sweepT);
        final lockupShiftY = 6.0 * (1.0 - sweepT);

        return IgnorePointer(
          ignoring: t >= 0.72,
          child: Opacity(
            opacity: curtainOpacity,
            child: ColoredBox(
              color: bg,
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Opacity(
                      opacity: lockupOpacity,
                      child: Transform.translate(
                        offset: Offset(0, lockupShiftY),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            SvgPicture.asset(
                              'assets/images/favicon.svg',
                              width: 56,
                              height: 64,
                              fit: BoxFit.contain,
                              colorFilter: ColorFilter.mode(
                                logoColor,
                                BlendMode.srcIn,
                              ),
                            ),
                            const SizedBox(height: 14),
                            SvgPicture.asset(
                              'assets/images/typo_part1.svg',
                              width: 102,
                              height: 28,
                              fit: BoxFit.contain,
                              colorFilter: ColorFilter.mode(
                                logoColor,
                                BlendMode.srcIn,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Transform.scale(
                      scaleX: sweepT,
                      alignment: Alignment.center,
                      child: Container(
                        width: 176,
                        height: 2,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(999),
                          gradient: const LinearGradient(
                            colors: [
                              Color(0x00D49A00),
                              Color(0xEBD49A00),
                              Color(0x00D49A00),
                            ],
                          ),
                          boxShadow: const [
                            BoxShadow(
                              color: Color(0x47D49A00),
                              blurRadius: 18,
                              spreadRadius: 1,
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
      },
    );
  }
}
