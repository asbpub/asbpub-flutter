import 'package:flutter/material.dart';

/// Paints clipped rounded content with the border stroked *above* the clip.
///
/// Wrapping a clipped child inside `Container(decoration: BoxDecoration(border,
/// borderRadius), clipBehavior: Clip.antiAlias)` causes Flutter to insert a
/// `Padding(borderWidth)` around a `ClipPath`, which feathers dark covers
/// against the light fill behind them and fractures corner accents on Impeller.
/// Keeping the outer shadow separate, clipping inside `ClipRRect`, and painting
/// the border on top eliminates corner haloing across cards and covers.
class AsbRoundedFrame extends StatelessWidget {
  const AsbRoundedFrame({
    super.key,
    required this.child,
    required this.radius,
    this.width,
    this.height,
    this.border,
    this.boxShadow,
    this.backgroundColor,
  });

  final Widget child;
  final double radius;
  final double? width;
  final double? height;
  final BoxBorder? border;
  final List<BoxShadow>? boxShadow;
  final Color? backgroundColor;

  @override
  Widget build(BuildContext context) {
    final br = BorderRadius.circular(radius);
    final inner = backgroundColor != null
        ? ColoredBox(color: backgroundColor!, child: child)
        : child;
    final clipped = ClipRRect(
      borderRadius: br,
      clipBehavior: Clip.antiAlias,
      child: inner,
    );

    final Widget framed = Stack(
      fit: (width != null && height != null)
          ? StackFit.expand
          : StackFit.passthrough,
      children: [
        clipped,
        if (border != null)
          Positioned.fill(
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: br,
                  border: border,
                ),
              ),
            ),
          ),
      ],
    );

    final Widget sized = (width != null || height != null)
        ? SizedBox(width: width, height: height, child: framed)
        : framed;

    if (boxShadow != null && boxShadow!.isNotEmpty) {
      return DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: br,
          boxShadow: boxShadow,
        ),
        child: sized,
      );
    }
    return sized;
  }
}
