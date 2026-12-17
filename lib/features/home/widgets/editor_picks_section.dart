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
    required this.freeWeekSlug,
    required this.onOpenWork,
  });

  final List<EditorPickItem> items;
  final Set<String> ownedSlugs;
  final String? freeWeekSlug;
  final ValueChanged<EditorPickItem> onOpenWork;

  @override
  State<AsbEditorPicksSection> createState() => _AsbEditorPicksSectionState();
}

class _AsbEditorPicksSectionState extends State<AsbEditorPicksSection> {
  int _activeIndex = 0;
  Timer? _autoTimer;

  @override
  void initState() {
    super.initState();
    _restartTimer();
  }

  @override
  void didUpdateWidget(covariant AsbEditorPicksSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.items.isNotEmpty && _activeIndex >= widget.items.length) {
      _activeIndex = 0;
    }
    if (oldWidget.items.length != widget.items.length) {
      _restartTimer();
    }
  }

  @override
  void dispose() {
    _autoTimer?.cancel();
    super.dispose();
  }

  void _restartTimer() {
    _autoTimer?.cancel();
    if (widget.items.length <= 1) return;
    _autoTimer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (!mounted || widget.items.length <= 1) return;
      // Wide desktop layouts use manual arrows; phones auto-rotate smoothly.
      if (MediaQuery.sizeOf(context).width >= 720) return;
      setState(() {
        _activeIndex = (_activeIndex + 1) % widget.items.length;
      });
    });
  }

  void _selectIndex(int index) {
    if (widget.items.isEmpty) return;
    setState(() {
      _activeIndex =
          ((index % widget.items.length) + widget.items.length) %
              widget.items.length;
    });
    _restartTimer();
  }

  void _step(int delta) => _selectIndex(_activeIndex + delta);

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
        label: 'دسترسی فعال',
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
    final current = items[_activeIndex.clamp(0, items.length - 1)];
    final isWide = MediaQuery.sizeOf(context).width >= 720;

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
              if (isWide && items.length > 1) ...[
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
          // Soft-Tilt 3-Cover Interactive Deck
          GestureDetector(
            onHorizontalDragEnd: items.length > 1
                ? (details) {
                    final v = details.primaryVelocity ?? 0;
                    if (v.abs() < 120) return;
                    _step(v > 0 ? 1 : -1);
                  }
                : null,
            child: SizedBox(
              height: 232,
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final centerX = constraints.maxWidth / 2;
                  final coverW = 148.0;
                  final coverH = 197.0;
                  final total = items.length;
                  final prevIdx = (_activeIndex - 1 + total) % total;
                  final nextIdx = (_activeIndex + 1) % total;

                  Widget buildCoverTile(int idx, int slot) {
                    // slot: 0 = center, -1 = prev (right in RTL), 1 = next (left in RTL)
                    final item = items[idx];
                    final isCenter = slot == 0;
                    final dx = slot * 84.0;
                    final dy = isCenter ? 0.0 : 12.0;
                    final scale = isCenter ? 1.0 : 0.84;
                    final tiltRad = slot * 6.0 * (math.pi / 180.0);

                    return AnimatedPositioned(
                      key: ValueKey('ep_cover_${item.slug}_$idx'),
                      duration: const Duration(milliseconds: 360),
                      curve: Curves.easeOutCubic,
                      left: centerX - (coverW / 2) + dx,
                      top: 14 + dy,
                      child: GestureDetector(
                        onTap: () {
                          if (isCenter) {
                            widget.onOpenWork(item);
                          } else {
                            _selectIndex(idx);
                          }
                        },
                        child: AnimatedScale(
                          duration: const Duration(milliseconds: 360),
                          curve: Curves.easeOutCubic,
                          scale: scale,
                          child: AnimatedOpacity(
                            duration: const Duration(milliseconds: 300),
                            opacity: isCenter ? 1.0 : 0.72,
                            child: Transform.rotate(
                              angle: tiltRad,
                              child: Container(
                                width: coverW,
                                height: coverH,
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                    color: isCenter
                                        ? AsbColors.ochre
                                            .withValues(alpha: 0.75)
                                        : palette.border,
                                    width: isCenter ? 1.5 : 1,
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color: Colors.black.withValues(
                                        alpha: isCenter ? 0.28 : 0.16,
                                      ),
                                      blurRadius: isCenter ? 22 : 12,
                                      offset: Offset(0, isCenter ? 10 : 6),
                                    ),
                                  ],
                                ),
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(9),
                                  child: item.fullCoverUrl.isNotEmpty
                                      ? CachedNetworkImage(
                                          cacheManager:
                                              AsbImageCacheManager.instance,
                                          imageUrl: item.fullCoverUrl,
                                          fit: BoxFit.cover,
                                        )
                                      : Container(color: palette.body),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    );
                  }

                  final tiles = <Widget>[];
                  if (total >= 3) {
                    tiles.add(buildCoverTile(nextIdx, 1));
                  }
                  if (total >= 2) {
                    tiles.add(buildCoverTile(prevIdx, -1));
                  }
                  tiles.add(buildCoverTile(_activeIndex, 0));

                  return Stack(
                    clipBehavior: Clip.none,
                    children: tiles,
                  );
                },
              ),
            ),
          ),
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
                    padding: const EdgeInsetsDirectional.only(start: 12),
                    decoration: const BoxDecoration(
                      border: BorderDirectional(
                        start: BorderSide(color: AsbColors.ochre, width: 3),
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
                    if (items.length > 1)
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: List.generate(items.length, (idx) {
                          final active = idx == _activeIndex;
                          return GestureDetector(
                            onTap: () => _selectIndex(idx),
                            behavior: HitTestBehavior.opaque,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 3,
                                vertical: 6,
                              ),
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 240),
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
                          );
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
  }
}
