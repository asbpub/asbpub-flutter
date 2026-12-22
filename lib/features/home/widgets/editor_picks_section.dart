import 'dart:async';
import 'dart:math' as math;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../../core/network/asb_image_cache.dart';
import '../../../core/providers/currency_preference.dart';
import '../../../core/services/spotlight_service.dart';
import '../../../core/theme/asb_tokens.dart';
import '../../../shared/widgets/asb_editorial_widgets.dart';
import '../../../shared/widgets/asb_icons.dart';

/// Soft-Tilt Coverflow editorial section: «به پیشنهاد سردبیر اسب».
/// Placed directly below «موضوع‌ها» on Home (`HomeScreen`).
class AsbEditorPicksSection extends StatefulWidget {
  const AsbEditorPicksSection({
    super.key,
    required this.items,
    required this.ownedSlugs,
    this.ownedAccessTypes = const <String, String>{},
    required this.freeWeekSlug,
    required this.onOpenWork,
  });

  final List<EditorPickItem> items;
  final Set<String> ownedSlugs;
  final Map<String, String> ownedAccessTypes;
  final String? freeWeekSlug;
  final ValueChanged<EditorPickItem> onOpenWork;

  @override
  State<AsbEditorPicksSection> createState() => _AsbEditorPicksSectionState();
}

class _AsbEditorPicksSectionState extends State<AsbEditorPicksSection>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _curved;
  double _startPos = 0.0;
  double _targetPos = 0.0;
  double _position = 0.0;
  Timer? _autoTimer;

  double get _currentPos {
    if (!_controller.isAnimating) return _position;
    return _startPos + (_targetPos - _startPos) * _curved.value;
  }

  int get _activeIndex {
    final len = widget.items.length;
    if (len <= 0) return 0;
    final rounded = _currentPos.round();
    return ((rounded % len) + len) % len;
  }

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 480),
    )..addStatusListener((status) {
        if (status == AnimationStatus.completed) {
          _position = _targetPos;
        }
      });
    _curved = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeOutCubic,
    );
    _restartTimer();
  }

  @override
  void didUpdateWidget(covariant AsbEditorPicksSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.items.length != widget.items.length) {
      _controller.stop();
      _position = 0.0;
      _startPos = 0.0;
      _targetPos = 0.0;
      _restartTimer();
    }
  }

  @override
  void dispose() {
    _autoTimer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _restartTimer() {
    _autoTimer?.cancel();
    if (widget.items.length <= 1) return;
    _autoTimer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (!mounted || widget.items.length <= 1) return;
      // Wide desktop layouts use manual arrows; phones auto-rotate smoothly.
      if (MediaQuery.sizeOf(context).width >= 720) return;
      _step(1, resetTimer: false);
    });
  }

  void _animateTo(double nextTarget, {bool resetTimer = true}) {
    final len = widget.items.length;
    if (len <= 1) return;
    final from = _currentPos;
    _startPos = from;
    _targetPos = nextTarget;
    _position = from;
    _controller
      ..value = 0.0
      ..forward();
    if (resetTimer) _restartTimer();
  }

  void _selectIndex(int index) {
    final len = widget.items.length;
    if (len <= 1) return;
    final cur = _activeIndex;
    var delta = (((index - cur) % len) + len) % len;
    if (delta > len / 2) delta -= len;
    if (delta == 0) {
      _animateTo(_currentPos.roundToDouble());
      return;
    }
    _animateTo(_currentPos.roundToDouble() + delta);
  }

  void _step(int delta, {bool resetTimer = true}) {
    _animateTo(_currentPos.roundToDouble() + delta, resetTimer: resetTimer);
  }

  double _coverOpacity(double absOff) {
    if (absOff <= 1.0) return 1.0 - (absOff * 0.28);
    if (absOff <= 1.85) {
      return (0.72 * (1.0 - ((absOff - 1.0) / 0.85))).clamp(0.0, 0.72);
    }
    return 0.0;
  }

  Widget _buildAccessPill(BuildContext context, EditorPickItem item) {
    final palette = context.asb;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    if (!item.isPremium) {
      return _pillBox(
        label: 'رایگان',
        fg: palette.badgeFree,
        bg: const Color(0x202E7D32),
        border: const Color(0x382E7D32),
      );
    }
    if (widget.ownedSlugs.contains(item.slug)) {
      return _pillBox(
        label: asbOwnedPillLabel(widget.ownedAccessTypes[item.slug]),
        svgIcon: AsbIcons.check,
        fg: isDark ? const Color(0xFFE2B02A) : const Color(0xFF8A6400),
        bg: const Color(0x28D49A00),
        border: const Color(0x42D49A00),
      );
    }
    if (widget.freeWeekSlug != null && widget.freeWeekSlug == item.slug) {
      return _pillBox(
        label: 'هدیه‌ی این هفته',
        svgIcon: AsbIcons.gift,
        fg: palette.badgeFree,
        bg: const Color(0x202E7D32),
        border: const Color(0x382E7D32),
      );
    }

    final summary = item.toWorkSummary();
    return ValueListenableBuilder<bool>(
      valueListenable: AsbCurrencyPreference.preferEuro,
      builder: (context, preferEuro, _) {
        final label = AsbCurrencyPreference.formatAccessPillPrice(
          summary,
          preferEuro: preferEuro,
        );
        final ltr = AsbCurrencyPreference.usesLtrDirection(
          summary,
          preferEuro: preferEuro,
        );
        return _pillBox(
          label: label,
          textDirection: ltr ? TextDirection.ltr : null,
          fg: isDark ? const Color(0xFFE2B02A) : const Color(0xFF8A6400),
          bg: const Color(0x24D49A00),
          border: const Color(0x42D49A00),
        );
      },
    );
  }

  Widget _pillBox({
    required String label,
    required Color fg,
    required Color bg,
    required Color border,
    String? svgIcon,
    TextDirection? textDirection,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (svgIcon != null) ...[
            AsbSvgIcon(svgIcon, size: 12, color: fg),
            const SizedBox(width: 5),
          ],
          Text(
            label,
            textDirection: textDirection,
            style: TextStyle(
              fontFamily: AsbFonts.ui,
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: fg,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.items.isEmpty) return const SizedBox.shrink();
    final palette = context.asb;
    final items = widget.items;
    final total = items.length;
    final isWide = MediaQuery.sizeOf(context).width >= 720;

    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final pos = _currentPos;
        final activeIdx = _activeIndex;
        final current = items[activeIdx];
        final baseIdx = pos.floor();
        final frac = pos - baseIdx;

        return Padding(
          padding: const EdgeInsets.fromLTRB(20, 26, 20, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const AsbSvgIcon(
                    AsbIcons.sparkle,
                    size: 20,
                    color: AsbColors.ochre,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'به پیشنهاد سردبیر اسب',
                      style: TextStyle(
                        fontFamily: AsbFonts.display,
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                        color: palette.textPrimary,
                      ),
                    ),
                  ),
                  if (isWide && total > 1) ...[
                    AsbArrowSquareButton(
                      icon: Icons.chevron_left_rounded,
                      onTap: () => _step(-1),
                    ),
                    const SizedBox(width: 8),
                    AsbArrowSquareButton(
                      icon: Icons.chevron_right_rounded,
                      onTap: () => _step(1),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 16),
              // Continuous GPU-composited Soft-Tilt Coverflow Deck
              MouseRegion(cursor: SystemMouseCursors.click, child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onHorizontalDragStart: total > 1
                    ? (_) {
                        _autoTimer?.cancel();
                        _position = _currentPos;
                        _controller.stop();
                      }
                    : null,
                onHorizontalDragUpdate: total > 1
                    ? (details) {
                        setState(() {
                          _position += details.delta.dx / 110.0;
                        });
                      }
                    : null,
                onHorizontalDragEnd: total > 1
                    ? (details) {
                        final v = details.primaryVelocity ?? 0;
                        double snapped;
                        if (v.abs() >= 180) {
                          snapped = (v > 0
                                  ? (_position + 0.35).ceil()
                                  : (_position - 0.35).floor())
                              .toDouble();
                        } else {
                          snapped = _position.roundToDouble();
                        }
                        _animateTo(snapped);
                      }
                    : null,
                onHorizontalDragCancel: total > 1
                    ? () => _animateTo(_position.roundToDouble())
                    : null,
                child: SizedBox(
                  height: 232,
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final centerX = constraints.maxWidth / 2;
                      const coverW = 148.0;
                      const coverH = 197.0;
                      final stepPx =
                          constraints.maxWidth < 340 ? 72.0 : 84.0;

                      final lanes = total == 1
                          ? const <int>[0]
                          : total == 2 && frac.abs() < 0.001
                              ? const <int>[-1, 0]
                              : const <int>[-2, -1, 0, 1, 2];

                      final entries = <({
                        int lane,
                        int wrappedIdx,
                        double offset,
                      })>[];
                      for (final lane in lanes) {
                        final offset = lane - frac;
                        if (offset.abs() > 1.85 && total > 1) continue;
                        final wrappedIdx =
                            (((baseIdx + lane) % total) + total) % total;
                        entries.add((
                          lane: lane,
                          wrappedIdx: wrappedIdx,
                          offset: offset,
                        ));
                      }

                      // Pick one canonical Key per wrappedIdx closest to center.
                      final primaryByIdx = <int, int>{};
                      final byDist = entries.toList()
                        ..sort((a, b) {
                          final cmp = a.offset.abs().compareTo(b.offset.abs());
                          if (cmp != 0) return cmp;
                          return a.lane.compareTo(b.lane);
                        });
                      for (final e in byDist) {
                        primaryByIdx.putIfAbsent(e.wrappedIdx, () => e.lane);
                      }

                      // Paint outer cards first, active center card on top.
                      entries.sort(
                        (a, b) => b.offset.abs().compareTo(a.offset.abs()),
                      );

                      final tiles = <Widget>[];
                      for (final entry in entries) {
                        final item = items[entry.wrappedIdx];
                        final absOff = entry.offset.abs();
                        final opacity = _coverOpacity(absOff);
                        if (opacity <= 0.01) continue;

                        final dx = entry.offset * stepPx;
                        final dy = absOff.clamp(0.0, 2.0) * 11.0;
                        final scale =
                            (1.0 - absOff.clamp(0.0, 2.0) * 0.16)
                                .clamp(0.68, 1.0);
                        final tiltRad = entry.offset.clamp(-1.8, 1.8) *
                            6.0 *
                            (math.pi / 180.0);
                        final isCenterVisual = absOff < 0.35;
                        final isPrimaryKey =
                            primaryByIdx[entry.wrappedIdx] == entry.lane;
                        final key = isPrimaryKey
                            ? ValueKey(
                                'ep_cover_${item.slug}_${entry.wrappedIdx}',
                              )
                            : ValueKey(
                                'ep_cover_ghost_${item.slug}_${entry.lane}',
                              );

                        final posKey = ValueKey(
                          'ep_pos_${item.slug}_${entry.wrappedIdx}_${isPrimaryKey ? 'p' : entry.lane}',
                        );

                        tiles.add(
                          Positioned(
                            key: posKey,
                            left: centerX - (coverW / 2),
                            top: 14,
                            child: Transform.translate(
                              offset: Offset(dx, dy),
                              child: Transform.scale(
                                scale: scale,
                                alignment: Alignment.center,
                                child: Transform.rotate(
                                  angle: tiltRad,
                                  child: Opacity(
                                    opacity: opacity,
                                    child: RepaintBoundary(
                                      child: GestureDetector(
                                        key: key,
                                        onTap: () {
                                          if (isCenterVisual &&
                                              entry.wrappedIdx == activeIdx) {
                                            widget.onOpenWork(item);
                                          } else {
                                            _selectIndex(entry.wrappedIdx);
                                          }
                                        },
                                        child: Container(
                                          width: coverW,
                                          height: coverH,
                                          decoration: BoxDecoration(
                                            borderRadius:
                                                BorderRadius.circular(10),
                                            border: Border.all(
                                              color: isCenterVisual
                                                  ? AsbColors.ochre
                                                      .withValues(alpha: 0.75)
                                                  : palette.border,
                                              width:
                                                  isCenterVisual ? 1.5 : 1,
                                            ),
                                            boxShadow: [
                                              BoxShadow(
                                                color: Colors.black.withValues(
                                                  alpha: isCenterVisual
                                                      ? 0.24
                                                      : 0.14,
                                                ),
                                                blurRadius:
                                                    isCenterVisual ? 18 : 10,
                                                offset: Offset(
                                                  0,
                                                  isCenterVisual ? 8 : 5,
                                                ),
                                              ),
                                            ],
                                          ),
                                          child: ClipRRect(
                                            borderRadius:
                                                BorderRadius.circular(9),
                                            child: item.fullCoverUrl.isNotEmpty
                                                ? CachedNetworkImage(
                                                    cacheManager:
                                                        AsbImageCacheManager
                                                            .instance,
                                                    imageUrl: item.fullCoverUrl,
                                                    memCacheWidth: 360,
                                                    fit: BoxFit.cover,
                                                  )
                                                : Container(
                                                    color: palette.body,
                                                  ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        );
                      }

                      return Stack(
                        clipBehavior: Clip.none,
                        children: tiles,
                      );
                    },
                  ),
                ),
              )),
              const SizedBox(height: 12),
              // Details card with fixed-height note box (zero height jump)
              Container(
                padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
                decoration: BoxDecoration(
                  color: palette.surface,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: palette.border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 220),
                      switchInCurve: Curves.easeOut,
                      switchOutCurve: Curves.easeIn,
                      layoutBuilder: (currentChild, previousChildren) {
                        return Stack(
                          alignment: AlignmentDirectional.topStart,
                          children: [
                            ...previousChildren,
                            ?currentChild,
                          ],
                        );
                      },
                      child: Column(
                        key: ValueKey('ep_info_${current.slug}_$activeIdx'),
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            current.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: AsbFonts.display,
                              fontSize: 20,
                              fontWeight: FontWeight.w700,
                              color: palette.textPrimary,
                            ),
                          ),
                          if (current.author.isNotEmpty) ...[
                            const SizedBox(height: 4),
                            Text(
                              'اثر ${current.author}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontFamily: AsbFonts.ui,
                                fontSize: 13.5,
                                color: palette.textSecondary,
                              ),
                            ),
                          ],
                          const SizedBox(height: 10),
                          Align(
                            alignment: AlignmentDirectional.centerStart,
                            child: _buildAccessPill(context, current),
                          ),
                          const SizedBox(height: 14),
                          SizedBox(
                            height: (94.0 *
                                    MediaQuery.textScalerOf(context)
                                        .scale(1.0)
                                        .clamp(1.0, 1.25))
                                .ceilToDouble(),
                            child: Container(
                              padding:
                                  const EdgeInsetsDirectional.only(start: 12),
                              decoration: const BoxDecoration(
                                border: BorderDirectional(
                                  start: BorderSide(
                                    color: AsbColors.ochre,
                                    width: 3,
                                  ),
                                ),
                              ),
                              child: Text(
                                current.note,
                                maxLines: 4,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontFamily: AsbFonts.primary,
                                  fontSize: 14,
                                  height: 1.68,
                                  color: palette.textPrimary,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        FilledButton(
                          onPressed: () => widget.onOpenWork(current),
                          style: FilledButton.styleFrom(
                            backgroundColor: AsbColors.ochre,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 22,
                              vertical: 10,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                          child: const Text(
                            'مطالعه',
                            style: TextStyle(
                              fontFamily: AsbFonts.ui,
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        const Spacer(),
                        if (total > 1)
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: List.generate(total, (idx) {
                              final active = idx == activeIdx;
                              return MouseRegion(cursor: SystemMouseCursors.click, child: GestureDetector(
                                onTap: () => _selectIndex(idx),
                                behavior: HitTestBehavior.opaque,
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 3,
                                    vertical: 6,
                                  ),
                                  child: AnimatedContainer(
                                    duration:
                                        const Duration(milliseconds: 240),
                                    width: active ? 22 : 7,
                                    height: 7,
                                    decoration: BoxDecoration(
                                      color: active
                                          ? AsbColors.ochre
                                          : palette.border,
                                      borderRadius: BorderRadius.circular(999),
                                    ),
                                  ),
                                ),
                              ));
                            }),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
