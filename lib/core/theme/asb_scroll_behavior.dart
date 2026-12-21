import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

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
    if (!isVertical || !_isDesktopPlatform(context)) {
      return super.buildScrollbar(context, child, details);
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
  late final AnimationController _animController;
  double _startOffset = 0.0;
  double _targetOffset = 0.0;
  bool _animating = false;

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 170),
    )..addListener(_onTick);
    _animController.addStatusListener((status) {
      if (status == AnimationStatus.completed ||
          status == AnimationStatus.dismissed) {
        _animating = false;
      }
    });
  }

  @override
  void dispose() {
    _animController.dispose();
    super.dispose();
  }

  ScrollController? _resolveController(BuildContext context) {
    return widget.controller ?? PrimaryScrollController.maybeOf(context);
  }

  void _onTick() {
    final controller = _resolveController(context);
    if (controller == null ||
        !controller.hasClients ||
        controller.positions.length != 1) {
      _animController.stop();
      _animating = false;
      return;
    }
    final pos = controller.position;
    final t = Curves.easeOutCubic.transform(_animController.value);
    final next = (_startOffset + (_targetOffset - _startOffset) * t)
        .clamp(pos.minScrollExtent, pos.maxScrollExtent);
    if ((pos.pixels - next).abs() > 0.1) {
      controller.jumpTo(next);
    }
  }

  void _handlePointerSignal(PointerSignalEvent event) {
    if (event is! PointerScrollEvent) return;
    if (event.kind != PointerDeviceKind.mouse) return;
    final dy = event.scrollDelta.dy;
    if (dy == 0 || event.scrollDelta.dx.abs() > dy.abs()) return;

    final controller = _resolveController(context);
    if (controller == null ||
        !controller.hasClients ||
        controller.positions.length != 1) {
      return;
    }
    final pos = controller.position;
    if (pos.maxScrollExtent <= pos.minScrollExtent) return;

    final baseTarget = _animating ? _targetOffset : pos.pixels;
    final desired = (baseTarget + dy * 1.15)
        .clamp(pos.minScrollExtent, pos.maxScrollExtent);
    if ((desired - pos.pixels).abs() < 0.5) return;

    GestureBinding.instance.pointerSignalResolver.register(event, (e) {
      if (!mounted) return;
      final c = _resolveController(context);
      if (c == null || !c.hasClients || c.positions.length != 1) return;
      final p = c.position;
      _startOffset = p.pixels;
      _targetOffset = desired.clamp(p.minScrollExtent, p.maxScrollExtent);
      _animating = true;
      _animController
        ..reset()
        ..forward();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerSignal: _handlePointerSignal,
      child: widget.child,
    );
  }
}
