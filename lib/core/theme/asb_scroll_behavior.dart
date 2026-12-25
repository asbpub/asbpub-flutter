import 'dart:math' as math;

import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

/// App-wide scroll behavior tuned for desktop craft and text selection:
/// - Excludes [PointerDeviceKind.mouse] from drag-scrolling so click-and-drag
///   selects text naturally on desktop instead of dragging the page.
/// - Anchors desktop vertical scrollbars to the physical right edge (even in
///   RTL `fa_IR` locale) with interactive warm-ochre styling from [AsbTheme].
/// - Smoothly animates discrete mouse-wheel ticks while keeping trackpad
///   scrolling native and 1:1.
class AsbScrollBehavior extends MaterialScrollBehavior {
  const AsbScrollBehavior();

  @override
  Set<PointerDeviceKind> get dragDevices => const <PointerDeviceKind>{
        PointerDeviceKind.touch,
        PointerDeviceKind.stylus,
        PointerDeviceKind.invertedStylus,
        PointerDeviceKind.trackpad,
        PointerDeviceKind.unknown,
      };

  bool _isDesktopPlatform(BuildContext context) {
    final platform = Theme.of(context).platform;
    return platform == TargetPlatform.windows ||
        platform == TargetPlatform.macOS ||
        platform == TargetPlatform.linux ||
        defaultTargetPlatform == TargetPlatform.windows ||
        defaultTargetPlatform == TargetPlatform.macOS ||
        defaultTargetPlatform == TargetPlatform.linux;
  }

  @override
  Widget buildScrollbar(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) {
    final isVertical = details.direction == AxisDirection.down ||
        details.direction == AxisDirection.up;
    if (!isVertical) {
      return super.buildScrollbar(context, child, details);
    }
    if (!_isDesktopPlatform(context)) {
      return Scrollbar(
        controller: details.controller,
        scrollbarOrientation: ScrollbarOrientation.right,
        child: child,
      );
    }

    final wrapped = _AsbSmoothWheelWrapper(
      controller: details.controller,
      child: child,
    );

    return Scrollbar(
      controller: details.controller,
      scrollbarOrientation: ScrollbarOrientation.right,
      interactive: true,
      child: wrapped,
    );
  }
}

class _AsbSmoothWheelWrapper extends StatefulWidget {
  const _AsbSmoothWheelWrapper({
    required this.controller,
    required this.child,
  });

  final ScrollController? controller;
  final Widget child;

  @override
  State<_AsbSmoothWheelWrapper> createState() => _AsbSmoothWheelWrapperState();
}

class _AsbSmoothWheelWrapperState extends State<_AsbSmoothWheelWrapper>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  double _targetOffset = 0.0;
  double _lastDrivenPixels = 0.0;
  Duration? _lastElapsed;
  bool _animating = false;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_onTick);
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  ScrollController? _resolveController() {
    final c = widget.controller;
    if (c == null || !c.hasClients || c.positions.length != 1) return null;
    return c;
  }

  void _stopTicker() {
    if (_ticker.isActive) {
      _ticker.stop();
    }
    _animating = false;
    _lastElapsed = null;
  }

  void _onTick(Duration elapsed) {
    final controller = _resolveController();
    if (controller == null) {
      _stopTicker();
      return;
    }
    final pos = controller.position;
    if ((pos.pixels - _lastDrivenPixels).abs() > 10.0) {
      // User took over via scrollbar drag, keyboard, or touch.
      _stopTicker();
      return;
    }
    final prevElapsed = _lastElapsed;
    _lastElapsed = elapsed;
    final dtSec = prevElapsed == null
        ? (1.0 / 60.0)
        : ((elapsed - prevElapsed).inMicroseconds / 1000000.0)
            .clamp(0.004, 0.05);

    final clampedTarget =
        _targetOffset.clamp(pos.minScrollExtent, pos.maxScrollExtent);
    final diff = clampedTarget - pos.pixels;
    if (diff.abs() < 0.5) {
      if ((pos.pixels - clampedTarget).abs() > 0.05) {
        controller.jumpTo(clampedTarget);
      }
      _lastDrivenPixels = clampedTarget;
      _stopTicker();
      return;
    }

    final factor = 1.0 - math.exp(-13.5 * dtSec);
    final next = (pos.pixels + diff * factor)
        .clamp(pos.minScrollExtent, pos.maxScrollExtent);
    _lastDrivenPixels = next;
    controller.jumpTo(next);
  }

  void _handlePointerSignal(PointerSignalEvent event) {
    if (event is! PointerScrollEvent) return;
    if (event.kind != PointerDeviceKind.mouse) return;
    if (HardwareKeyboard.instance.isControlPressed ||
        HardwareKeyboard.instance.isMetaPressed) {
      return;
    }
    final dy = event.scrollDelta.dy;
    if (dy == 0 || event.scrollDelta.dx.abs() > dy.abs()) return;
    // Let ultra-tiny sub-pixel deltas pass natively while smoothing all real mouse-wheel ticks.
    if (dy.abs() < 8.0) return;

    final controller = _resolveController();
    if (controller == null) return;
    final pos = controller.position;
    if (pos.maxScrollExtent <= pos.minScrollExtent) return;

    final baseTarget = _animating ? _targetOffset : pos.pixels;
    final desired =
        (baseTarget + dy).clamp(pos.minScrollExtent, pos.maxScrollExtent);
    if ((desired - pos.pixels).abs() < 0.5) return;

    GestureBinding.instance.pointerSignalResolver.register(event, (e) {
      if (!mounted) return;
      final c = _resolveController();
      if (c == null) return;
      final p = c.position;
      _targetOffset = desired.clamp(p.minScrollExtent, p.maxScrollExtent);
      _lastDrivenPixels = p.pixels;
      _animating = true;
      if (!_ticker.isActive) {
        _lastElapsed = null;
        _ticker.start();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerDown: (_) => _stopTicker(),
      onPointerSignal: _handlePointerSignal,
      child: widget.child,
    );
  }
}
