import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/models/landing_model.dart';
import '../../core/models/preorder_model.dart';
import '../../core/network/asb_image_cache.dart';
import '../../core/providers/catalog_providers.dart';
import '../../core/theme/asb_tokens.dart';
import '../../core/utils/persian_utils.dart';
import '../../core/utils/platform_utils.dart';
import '../../shared/widgets/asb_adaptive_sheet.dart';
import '../../shared/widgets/asb_editorial_widgets.dart';
import '../../shared/widgets/asb_landing_blocks_view.dart';
import '../../shared/widgets/asb_pull_to_refresh.dart';
import '../../shared/widgets/asb_rounded_frame.dart';
import '../auth/auth_modal.dart';
import '../auth/auth_provider.dart';
import '../shell/desktop_top_bar.dart';
import '../commerce/checkout_sheet.dart';
import 'custom_landing_screen.dart';
import 'excerpt_deck.dart';

Color _parseHexColor(String? raw, Color fallback) {
  final s = (raw ?? '').trim();
  if (!s.startsWith('#')) return fallback;
  final hex = s.substring(1);
  if (hex.length == 6) {
    final v = int.tryParse('FF$hex', radix: 16);
    if (v != null) return Color(v);
  }
  if (hex.length == 8) {
    final v = int.tryParse(hex, radix: 16);
    if (v != null) return Color(v);
  }
  return fallback;
}

String _plainSummary(String htmlOrText) {
  return htmlOrText
      .replaceAll(RegExp(r'<[^>]*>'), ' ')
      .replaceAll('&nbsp;', ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
}

/// Self-contained 1s live countdown tiles isolated in a `RepaintBoundary`.
class PreorderCountdownTiles extends StatefulWidget {
  const PreorderCountdownTiles({
    super.key,
    required this.releaseIso,
    this.goldColor = const Color(0xFFE2AE1C),
    this.compact = false,
  });

  final String releaseIso;
  final Color goldColor;
  final bool compact;

  @override
  State<PreorderCountdownTiles> createState() => _PreorderCountdownTilesState();
}

class _PreorderCountdownTilesState extends State<PreorderCountdownTiles> {
  Timer? _timer;
  late PreorderCountdownParts _parts;

  @override
  void initState() {
    super.initState();
    _refresh();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) _refresh();
    });
  }

  @override
  void didUpdateWidget(covariant PreorderCountdownTiles oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.releaseIso != widget.releaseIso) {
      _refresh();
    }
  }

  void _refresh() {
    final next = computePreorderCountdown(widget.releaseIso, DateTime.now());
    if (mounted) setState(() => _parts = next);
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cells = [
      (n: _parts.days, label: 'روز'),
      (n: _parts.hours, label: 'ساعت'),
      (n: _parts.minutes, label: 'دقیقه'),
      (n: _parts.seconds, label: 'ثانیه'),
    ];
    final minW = widget.compact ? 40.0 : 58.0;
    final numSize = widget.compact ? 16.0 : 22.0;

    return RepaintBoundary(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < cells.length; i++) ...[
            Container(
              constraints: BoxConstraints(minWidth: minW),
              padding: EdgeInsets.symmetric(
                horizontal: widget.compact ? 6 : 10,
                vertical: widget.compact ? 5 : 8,
              ),
              decoration: BoxDecoration(
                color: const Color(0xFFF5F1E6).withValues(alpha: 0.06),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: widget.goldColor.withValues(alpha: 0.28),
                ),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    PersianUtils.toPersianDigits(
                      i == 0
                          ? cells[i].n
                          : cells[i].n.toString().padLeft(2, '0'),
                    ),
                    style: TextStyle(
                      fontFamily: AsbFonts.ui,
                      fontSize: numSize,
                      fontWeight: FontWeight.w700,
                      color: const Color(0xFFF5F1E6),
                      height: 1.15,
                    ),
                  ),
                  if (!widget.compact) ...[
                    const SizedBox(height: 2),
                    Text(
                      cells[i].label,
                      style: TextStyle(
                        fontFamily: AsbFonts.ui,
                        fontSize: 10.5,
                        color: const Color(0xFFF5F1E6).withValues(alpha: 0.52),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (i < cells.length - 1)
              Padding(
                padding: EdgeInsets.symmetric(horizontal: widget.compact ? 4 : 6),
                child: Text(
                  ':',
                  style: TextStyle(
                    fontFamily: AsbFonts.ui,
                    fontSize: numSize * 0.9,
                    fontWeight: FontWeight.w600,
                    color: const Color(0xFFF5F1E6).withValues(alpha: 0.35),
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }
}

/// Atmospheric preorder landing page mirrored from `templates/preorder_template.html`.
class PreorderScreen extends ConsumerWidget {
  const PreorderScreen({
    super.key,
    required this.slug,
    this.initialItem,
    this.bypassCustomLanding = false,
  });

  final String slug;
  final PreorderItem? initialItem;
  final bool bypassCustomLanding;

  Future<void> _openPreorderCheckout(
    BuildContext context,
    WidgetRef ref,
    PreorderItem item,
  ) async {
    final auth = ref.read(authProvider);
    if (!auth.isLoggedIn) {
      final ok = await showAsbAuthModal(context);
      if (!ok || !context.mounted) return;
    }
    await showAsbAdaptiveSheet<bool>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      backgroundColor: context.asb.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => CheckoutSheet(
        slug: item.slug,
        title: item.title,
        price: item.effectivePreorderPrice,
        hasPaypal: item.paypal,
        paypalPrice: item.paypalPrice,
        returnTo: '/preorder/${item.slug}',
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final preorderAsync = ref.watch(preorderProvider);
    final item = preorderAsync.valueOrNull?.bySlug(slug) ?? initialItem;

    if (!bypassCustomLanding &&
        item != null &&
        AsbLandingUrlPolicy.isTrustedUrl(item.customLandingUrl)) {
      return CustomLandingScreen(
        args: AsbCustomLandingArgs(
          url: item.customLandingUrl,
          title: item.title,
          fallbackRoute: '/preorder/${Uri.encodeComponent(item.slug)}',
          slug: item.slug,
          price: item.effectivePreorderPrice,
          hasPaypal: item.paypal,
          paypalPrice: item.paypalPrice,
          isPreorder: true,
          releaseIso: item.releaseIso,
        ),
        onShowStandardView: () => context.pushReplacement(
          '/preorder/${Uri.encodeComponent(item.slug)}?standard=1',
        ),
      );
    }

    if (item == null) {
      return Scaffold(
        appBar: asbAdaptiveWordmarkHeader(context, showBack: true),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('اطلاعات پیش‌خرید این اثر در دسترس نیست.'),
                const SizedBox(height: 12),
                TextButton(
                  onPressed: () => context.pushReplacement('/work/$slug'),
                  child: const Text('مشاهده‌ی صفحه‌ی اثر'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final bgNight = _parseHexColor(item.theme['bg'], const Color(0xFF100F0D));
    final gold = _parseHexColor(item.theme['gold'], const Color(0xFFE2AE1C));
    final ink = _parseHexColor(item.theme['ink'], const Color(0xFF100F0D));
    const cream = Color(0xFFF5F1E6);
    final summaryText = _plainSummary(item.summary);
    final hasDiscount =
        item.price > item.effectivePreorderPrice && item.price > 0;
    final discountPct = hasDiscount
        ? (((item.price - item.effectivePreorderPrice) * 100) ~/ item.price)
        : 0;

    return Scaffold(
      backgroundColor: bgNight,
      appBar: asbAdaptiveWordmarkHeader(context, showBack: true),
      body: AsbPullToRefresh(
        onRefresh: () async {
          ref.invalidate(preorderProvider);
          await ref.read(catalogProvider.notifier).refresh();
        },
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.fromLTRB(
            asbCenteredHorizontalPadding(
              MediaQuery.sizeOf(context).width,
              maxWidth: 920,
            ),
            asbPageTopPadding(context, mobile: 20, desktop: 40),
            asbCenteredHorizontalPadding(
              MediaQuery.sizeOf(context).width,
              maxWidth: 920,
            ),
            AsbSpacing.screenBottomClearance,
          ),
        children: [
          Center(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: gold.withValues(alpha: 0.45)),
                color: gold.withValues(alpha: 0.1),
              ),
              child: Text(
                'پیش‌خرید نسخه‌ی کامل',
                style: TextStyle(
                  fontFamily: AsbFonts.ui,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: gold,
                ),
              ),
            ),
          ),
          const SizedBox(height: 14),
          Text(
            item.title,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontFamily: AsbFonts.display,
              fontSize: 28,
              fontWeight: FontWeight.w700,
              color: cream,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            [
              if (item.author.isNotEmpty) 'نوشته‌ی ${item.author}',
              if (item.translator.isNotEmpty) 'ترجمه‌ی ${item.translator}',
            ].join(' • '),
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: AsbFonts.ui,
              fontSize: 13.5,
              color: cream.withValues(alpha: 0.78),
            ),
          ),
          if (item.hook.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(
              item.hook,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: AsbFonts.primary,
                fontSize: 15,
                height: 1.8,
                color: cream.withValues(alpha: 0.88),
              ),
            ),
          ],
          if (item.fullCoverUrl.isNotEmpty) ...[
            const SizedBox(height: 22),
            Center(
              child: SizedBox(
                width: 196,
                child: AsbRoundedFrame(
                  radius: 12,
                  boxShadow: [
                    BoxShadow(
                      color: gold.withValues(alpha: 0.18),
                      blurRadius: 28,
                      offset: const Offset(0, 12),
                    ),
                  ],
                  child: AspectRatio(
                    aspectRatio: AsbSpacing.bookCoverAspectRatio,
                    child: CachedNetworkImage(
                      cacheManager: AsbImageCacheManager.instance,
                      imageUrl: item.fullCoverUrl,
                      fit: BoxFit.cover,
                    ),
                  ),
                ),
              ),
            ),
          ],
          if (item.releaseIso.isNotEmpty) ...[
            const SizedBox(height: 24),
            Center(
              child: Text(
                'زمان باقی‌مانده تا انتشار',
                style: TextStyle(
                  fontFamily: AsbFonts.ui,
                  fontSize: 12.5,
                  color: gold,
                ),
              ),
            ),
            const SizedBox(height: 10),
            Center(
              child: PreorderCountdownTiles(
                releaseIso: item.releaseIso,
                goldColor: gold,
              ),
            ),
          ],
          const SizedBox(height: 24),
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: const Color(0xFF151515),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: gold.withValues(alpha: 0.4)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (item.paypal && item.paypalPrice != null) ...[
                  Text(
                    'خارج از ایران',
                    style: TextStyle(
                      fontFamily: AsbFonts.ui,
                      fontSize: 12,
                      color: cream.withValues(alpha: 0.65),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Directionality(
                    textDirection: TextDirection.ltr,
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            '€${item.paypalPrice!.toStringAsFixed(2)}',
                            style: const TextStyle(
                              fontFamily: AsbFonts.ui,
                              fontSize: 20,
                              fontWeight: FontWeight.w700,
                              color: cream,
                            ),
                          ),
                          if (item.priceEur != null &&
                              item.priceEur! > item.paypalPrice!) ...[
                            const SizedBox(width: 8),
                            Text(
                              '€${item.priceEur!.toStringAsFixed(2)}',
                              style: TextStyle(
                                fontFamily: AsbFonts.ui,
                                fontSize: 14,
                                decoration: TextDecoration.lineThrough,
                                color: cream.withValues(alpha: 0.45),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                if (item.effectivePreorderPrice > 0) ...[
                  Text(
                    'داخل ایران',
                    style: TextStyle(
                      fontFamily: AsbFonts.ui,
                      fontSize: 12,
                      color: cream.withValues(alpha: 0.65),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 10,
                    children: [
                      Text(
                        PersianUtils.formatToman(item.effectivePreorderPrice),
                        style: const TextStyle(
                          fontFamily: AsbFonts.ui,
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                          color: cream,
                        ),
                      ),
                      if (hasDiscount)
                        Text(
                          PersianUtils.formatToman(item.price),
                          style: TextStyle(
                            fontFamily: AsbFonts.ui,
                            fontSize: 13.5,
                            decoration: TextDecoration.lineThrough,
                            color: cream.withValues(alpha: 0.45),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 16),
                ],
                FilledButton(
                  onPressed: () => _openPreorderCheckout(context, ref, item),
                  style: FilledButton.styleFrom(
                    backgroundColor: gold,
                    foregroundColor: ink,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: Text(
                    discountPct > 0
                        ? 'پیش‌خرید با ${PersianUtils.toPersianDigits(discountPct)} درصد تخفیف'
                        : 'پیش‌خرید نسخه‌ی کامل',
                    style: const TextStyle(
                      fontFamily: AsbFonts.ui,
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  'هم‌زمان با انتشار در «کتاب‌خانه‌ی شما» در دسترس خواهد بود.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: AsbFonts.ui,
                    fontSize: 12,
                    color: cream.withValues(alpha: 0.65),
                  ),
                ),
                if (item.formattedRelease.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                    'تاریخ انتشار: ${item.formattedRelease}',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontFamily: AsbFonts.ui,
                      fontSize: 12,
                      color: gold.withValues(alpha: 0.9),
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (summaryText.isNotEmpty) ...[
            const SizedBox(height: 24),
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: const Color(0xFF171614),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: cream.withValues(alpha: 0.1)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'درباره‌ی «${item.title}»',
                    style: TextStyle(
                      fontFamily: AsbFonts.ui,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: gold,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    summaryText,
                    style: TextStyle(
                      fontFamily: AsbFonts.primary,
                      fontSize: 15,
                      height: 1.9,
                      color: cream.withValues(alpha: 0.88),
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (item.excerpts.isNotEmpty) ...[
            const SizedBox(height: 20),
            AsbExcerptDeck(workTitle: item.title, items: item.excerpts),
          ],
          if (item.landingBlocks.isNotEmpty) ...[
            const SizedBox(height: 24),
            AsbLandingBlocksView(
              blocks: item.landingBlocks,
              workTitle: item.title,
              defaultReleaseIso: item.releaseIso,
              accentColor: gold,
              darkCanvas: true,
              onAction: (action) {
                switch (action.action) {
                  case 'buy':
                  case 'preorder':
                    _openPreorderCheckout(context, ref, item);
                    break;
                  case 'read':
                    final s = action.slug.isNotEmpty ? action.slug : item.slug;
                    context.push('/reader/${Uri.encodeComponent(s)}');
                    break;
                  case 'open_work':
                    if (action.slug.isNotEmpty) {
                      context.push('/work/${Uri.encodeComponent(action.slug)}');
                    }
                    break;
                  case 'open_series':
                    if (action.slug.isNotEmpty) {
                      context.push('/series/${Uri.encodeComponent(action.slug)}');
                    }
                    break;
                }
              },
            ),
          ],
        ],
        ),
      ),
    );
  }
}
