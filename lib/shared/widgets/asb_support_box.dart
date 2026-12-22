import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/theme/asb_tokens.dart';
import '../../core/utils/persian_utils.dart';
import 'asb_support_animations.dart';
import 'asb_text_context_menu.dart';

/// Shared free-work support card mirroring `.story-support-box` in
/// `asbpub/templates/template.html:485-521`, `css/src/14-support-box.css`,
/// and `css/src/28-story-refinements.css`.
///
/// Used both in `WorkDetailScreen` (Magazine, Flash Fiction, and Story pages)
/// and at the end of `ReaderScreen` right below «پایان».
class AsbSupportBox extends StatefulWidget {
  const AsbSupportBox({
    super.key,
    required this.title,
    required this.onOpenTip,
    this.creatorName = '',
    this.surfaceColor,
    this.bodyColor,
    this.borderColor,
    this.textPrimary,
    this.textSecondary,
    this.textMuted,
  });

  final String title;
  final String creatorName;
  final ValueChanged<int> onOpenTip;
  final Color? surfaceColor;
  final Color? bodyColor;
  final Color? borderColor;
  final Color? textPrimary;
  final Color? textSecondary;
  final Color? textMuted;

  @override
  State<AsbSupportBox> createState() => _AsbSupportBoxState();
}

class _AsbSupportBoxState extends State<AsbSupportBox>
    with SingleTickerProviderStateMixin {
  static const int _minAmount = 20000;
  static const int _maxAmount = 50000000;

  static const _quickAmounts = [
    (amount: 40000, label: '۴۰ هزار تومان', suggested: false),
    (amount: 80000, label: '۸۰ هزار تومان', suggested: true),
    (amount: 120000, label: '۱۲۰ هزار تومان', suggested: false),
  ];

  final TextEditingController _amountCtrl = TextEditingController();
  final FocusNode _focusNode = FocusNode();
  int? _activePreset;
  bool _settled = false;
  bool _boxHovered = false;
  bool _submitHovered = false;
  int _inviteCycles = 0;
  static const int _maxInviteCycles = 2;
  String? _errorText;
  late final AnimationController _ringCtrl;
  Timer? _ringPauseTimer;

  @override
  void initState() {
    super.initState();
    _ringCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2200),
    )..addStatusListener((status) {
        if (status == AnimationStatus.completed && mounted && !_settled) {
          _inviteCycles++;
          if (_inviteCycles >= _maxInviteCycles) {
            _settled = true;
            return;
          }
          _ringPauseTimer?.cancel();
          _ringPauseTimer = Timer(const Duration(milliseconds: 1200), () {
            if (mounted && !_settled) {
              _ringCtrl.forward(from: 0);
            }
          });
        }
      });
    _focusNode.addListener(() {
      if (_focusNode.hasFocus && !_settled) {
        _settleInvite();
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_settled && !MediaQuery.disableAnimationsOf(context)) {
      if (!_ringCtrl.isAnimating && (_ringPauseTimer?.isActive != true)) {
        _ringCtrl.forward(from: 0);
      }
    } else if (_ringCtrl.isAnimating) {
      _ringCtrl.stop();
    }
  }

  @override
  void dispose() {
    _ringPauseTimer?.cancel();
    _ringCtrl.dispose();
    _focusNode.dispose();
    _amountCtrl.dispose();
    super.dispose();
  }

  void _settleInvite() {
    if (_settled) return;
    _ringPauseTimer?.cancel();
    _ringCtrl.stop();
    setState(() => _settled = true);
  }

  void _onAmountChanged(String value) {
    _settleInvite();
    final digits = PersianUtils.toLatinDigits(value)
        .replaceAll(RegExp(r'[^0-9]'), '');
    final formatted = digits.isEmpty
        ? ''
        : PersianUtils.formatNumber(int.tryParse(digits) ?? 0);
    if (_amountCtrl.text != formatted) {
      _amountCtrl.value = TextEditingValue(
        text: formatted,
        selection: TextSelection.collapsed(offset: formatted.length),
      );
    }
    if (_errorText != null || _activePreset != null) {
      setState(() {
        _errorText = null;
        _activePreset = null;
      });
    } else {
      setState(() {});
    }
  }

  void _handlePresetTap(int amount) {
    setState(() {
      _activePreset = amount;
      _errorText = null;
    });
    widget.onOpenTip(amount);
  }

  void _handleSubmit() {
    final digits = PersianUtils.toLatinDigits(_amountCtrl.text)
        .replaceAll(RegExp(r'[^0-9]'), '');
    final parsed = int.tryParse(digits) ?? 0;
    if (parsed < _minAmount) {
      setState(() {
        _errorText =
            'حداقل مبلغ برای حمایت ${PersianUtils.formatNumber(_minAmount)} تومان است.';
      });
      _focusNode.requestFocus();
      return;
    }
    final clamped = math.min(parsed, _maxAmount);
    setState(() => _errorText = null);
    widget.onOpenTip(clamped);
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    final surface = widget.surfaceColor ?? palette.surface;
    final body = widget.bodyColor ?? palette.body;
    final border = widget.borderColor ?? palette.border;
    final textPrimary = widget.textPrimary ?? palette.textPrimary;
    final textSecondary = widget.textSecondary ?? palette.textSecondary;
    final textMuted = widget.textMuted ?? palette.textMuted;

    final stackQuickButtons = MediaQuery.sizeOf(context).width <= 600;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return MouseRegion(
      onEnter: (_) => setState(() => _boxHovered = true),
      onExit: (_) => setState(() => _boxHovered = false),
      child: TweenAnimationBuilder<Color?>(
        tween: ColorTween(end: _boxHovered ? AsbColors.ochre : border),
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
        builder: (context, animatedBorderColor, child) => CustomPaint(
          painter: _DashedRoundedBorderPainter(
            color: animatedBorderColor ?? border,
            radius: 16,
          ),
          child: child,
        ),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 28),
          decoration: BoxDecoration(
            color: surface,
            borderRadius: BorderRadius.circular(16),
            boxShadow: _boxHovered
                ? [
                    BoxShadow(
                      color:
                          AsbColors.ochre.withValues(alpha: isDark ? 0.14 : 0.10),
                      blurRadius: 25,
                      offset: const Offset(0, 8),
                    ),
                  ]
                : const [
                    BoxShadow(
                      color: Color(0x05000000),
                      blurRadius: 20,
                      offset: Offset(0, 4),
                    ),
                  ],
          ),
          child: Column(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Column(
                children: [
                  Text(
                    'از خواندن «${widget.title}» لذت بردید؟',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontFamily: AsbFonts.display,
                      fontSize: 18.4,
                      fontWeight: FontWeight.w700,
                      height: 1.7,
                      color: textPrimary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'با حمایت شما چابک‌تر پیش می‌رویم.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontFamily: AsbFonts.primary,
                      fontSize: 14.7,
                      height: 1.8,
                      color: textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 22),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (stackQuickButtons)
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (var i = 0; i < _quickAmounts.length; i++) ...[
                          if (i > 0) const SizedBox(height: 8),
                          _QuickAmountButton(
                            label: _quickAmounts[i].label,
                            isSuggested: _quickAmounts[i].suggested,
                            isActive: _activePreset == _quickAmounts[i].amount,
                            borderColor: border,
                            textSecondary: textSecondary,
                            onTap: () =>
                                _handlePresetTap(_quickAmounts[i].amount),
                          ),
                        ],
                      ],
                    )
                  else
                    Row(
                      children: [
                        for (var i = 0; i < _quickAmounts.length; i++) ...[
                          if (i > 0) const SizedBox(width: 9.6),
                          Expanded(
                            child: _QuickAmountButton(
                              label: _quickAmounts[i].label,
                              isSuggested: _quickAmounts[i].suggested,
                              isActive: _activePreset == _quickAmounts[i].amount,
                              borderColor: border,
                              textSecondary: textSecondary,
                              onTap: () =>
                                  _handlePresetTap(_quickAmounts[i].amount),
                            ),
                          ),
                        ],
                      ],
                    ),
                  const SizedBox(height: 14),
                  if (stackQuickButtons) ...[
                    _buildAmountField(
                      body: body,
                      border: border,
                      textPrimary: textPrimary,
                      textSecondary: textSecondary,
                      textMuted: textMuted,
                    ),
                    if (_errorText != null) ...[
                      const SizedBox(height: 8),
                      Text(
                        _errorText!,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontFamily: AsbFonts.ui,
                          fontSize: 12.5,
                          color: AsbColors.highlightRed,
                        ),
                      ),
                    ],
                    const SizedBox(height: 10),
                    _buildSubmitButton(),
                  ] else ...[
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Expanded(
                          child: _buildAmountField(
                            body: body,
                            border: border,
                            textPrimary: textPrimary,
                            textSecondary: textSecondary,
                            textMuted: textMuted,
                          ),
                        ),
                        const SizedBox(width: 9.6),
                        _buildSubmitButton(),
                      ],
                    ),
                    if (_errorText != null) ...[
                      const SizedBox(height: 8),
                      Text(
                        _errorText!,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontFamily: AsbFonts.ui,
                          fontSize: 12.5,
                          color: AsbColors.highlightRed,
                        ),
                      ),
                    ],
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    ),
    );
  }

  Widget _buildAmountField({
    required Color body,
    required Color border,
    required Color textPrimary,
    required Color textSecondary,
    required Color textMuted,
  }) {
    final disabledAnim = MediaQuery.disableAnimationsOf(context);
    return AnimatedBuilder(
      animation: _ringCtrl,
      builder: (_, child) {
        final glow = (_settled || disabledAnim)
            ? 0.0
            : math.sin(_ringCtrl.value * math.pi).clamp(0.0, 1.0);
        return Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            boxShadow: glow > 0.02
                ? [
                    BoxShadow(
                      color: AsbColors.ochre.withValues(alpha: 0.24 * glow),
                      blurRadius: 10 * glow,
                      spreadRadius: 1.5 * glow,
                    ),
                  ]
                : null,
          ),
          child: child,
        );
      },
      child: TextField(
        controller: _amountCtrl,
        contextMenuBuilder: buildAsbTextContextMenu,
        focusNode: _focusNode,
        keyboardType: TextInputType.number,
        textInputAction: TextInputAction.done,
        inputFormatters: const [_PersianThousandsInputFormatter()],
        textDirection: _amountCtrl.text.isEmpty ? TextDirection.rtl : TextDirection.ltr,
        textAlign: _amountCtrl.text.isEmpty ? TextAlign.right : TextAlign.left,
        onChanged: _onAmountChanged,
        onSubmitted: (_) => _handleSubmit(),
        style: TextStyle(
          fontFamily: AsbFonts.primary,
          fontSize: 15,
          color: textPrimary,
        ),
        decoration: InputDecoration(
          hintText: 'مبلغ ویژه‌تر',
          hintTextDirection: TextDirection.rtl,
          hintStyle: TextStyle(
            fontFamily: AsbFonts.ui,
            fontSize: 13.5,
            color: textMuted,
          ),
          suffixIcon: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  'تومان',
                  style: TextStyle(
                    fontFamily: AsbFonts.ui,
                    fontSize: 12.5,
                    color: textSecondary,
                  ),
                ),
              ],
            ),
          ),
          filled: true,
          fillColor: body,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 14,
            vertical: 12,
          ),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
            borderSide: BorderSide(color: border),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
            borderSide: BorderSide(
              color: _settled
                  ? border
                  : AsbColors.ochre.withValues(alpha: 0.45),
            ),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
            borderSide: const BorderSide(color: AsbColors.ochre),
          ),
        ),
      ),
    );
  }

  Widget _buildSubmitButton() {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _submitHovered = true),
      onExit: (_) => setState(() => _submitHovered = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOut,
        height: 46,
        transform: Matrix4.translationValues(0, _submitHovered ? -1.0 : 0.0, 0),
        child: FilledButton.icon(
          onPressed: _handleSubmit,
          icon: const AsbSupportHeartIcon(
            size: 18,
            color: Colors.white,
          ),
          label: const Text(
            'حمایت از پدیدآورنده',
            style: TextStyle(
              fontFamily: AsbFonts.ui,
              fontSize: 14.2,
              fontWeight: FontWeight.w600,
            ),
          ),
          style: FilledButton.styleFrom(
            backgroundColor:
                _submitHovered ? AsbColors.ochreHover : AsbColors.ochre,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
            ),
          ),
        ),
      ),
    );
  }
}

class _PersianThousandsInputFormatter extends TextInputFormatter {
  const _PersianThousandsInputFormatter();

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final digits = PersianUtils.toLatinDigits(newValue.text)
        .replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.isEmpty) {
      return const TextEditingValue(
        text: '',
        selection: TextSelection.collapsed(offset: 0),
      );
    }
    final parsed = int.tryParse(digits);
    if (parsed == null) return oldValue;
    final formatted = PersianUtils.formatNumber(parsed);
    return TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(offset: formatted.length),
    );
  }
}

class _QuickAmountButton extends StatefulWidget {
  const _QuickAmountButton({
    required this.label,
    required this.isSuggested,
    required this.isActive,
    required this.borderColor,
    required this.textSecondary,
    required this.onTap,
  });

  final String label;
  final bool isSuggested;
  final bool isActive;
  final Color borderColor;
  final Color textSecondary;
  final VoidCallback onTap;

  @override
  State<_QuickAmountButton> createState() => _QuickAmountButtonState();
}

class _QuickAmountButtonState extends State<_QuickAmountButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final highlighted = widget.isActive || widget.isSuggested || _hovered;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10.5),
          decoration: BoxDecoration(
            color: widget.isActive
                ? AsbColors.ochre.withValues(alpha: 0.12)
                : (_hovered
                    ? AsbColors.ochre.withValues(alpha: 0.06)
                    : Colors.transparent),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: (widget.isActive || _hovered)
                  ? AsbColors.ochre
                  : (widget.isSuggested
                      ? AsbColors.ochre.withValues(alpha: 0.55)
                      : widget.borderColor),
            ),
          ),
          alignment: Alignment.center,
          child: AnimatedDefaultTextStyle(
            duration: const Duration(milliseconds: 180),
            style: TextStyle(
              fontFamily: AsbFonts.ui,
              fontSize: 13.6,
              fontWeight: FontWeight.w600,
              color: highlighted ? AsbColors.ochre : widget.textSecondary,
            ),
            child: Text(widget.label),
          ),
        ),
      ),
    );
  }
}

class _DashedRoundedBorderPainter extends CustomPainter {
  const _DashedRoundedBorderPainter({
    required this.color,
    required this.radius,
  });

  final Color color;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final rrect = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(radius),
    );
    final path = Path()..addRRect(rrect);
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;

    const dashWidth = 6.0;
    const dashSpace = 4.5;
    for (final metric in path.computeMetrics()) {
      var distance = 0.0;
      while (distance < metric.length) {
        final end = math.min(distance + dashWidth, metric.length);
        canvas.drawPath(metric.extractPath(distance, end), paint);
        distance += dashWidth + dashSpace;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DashedRoundedBorderPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.radius != radius;
}
