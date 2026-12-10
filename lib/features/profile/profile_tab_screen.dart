import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';

import '../../core/providers/catalog_providers.dart';
import '../../core/services/update_service.dart';
import '../../core/theme/asb_tokens.dart';
import '../../core/utils/persian_utils.dart';
import '../../shared/widgets/asb_icons.dart';
import '../../shared/widgets/asb_pull_to_refresh.dart';
import '../auth/auth_modal.dart';
import '../auth/auth_provider.dart';
import '../library/library_service.dart';
import 'profile_service.dart';

class ProfileTabScreen extends ConsumerStatefulWidget {
  const ProfileTabScreen({super.key});

  @override
  ConsumerState<ProfileTabScreen> createState() => _ProfileTabScreenState();
}

class _ProfileTabScreenState extends ConsumerState<ProfileTabScreen> {
  NotificationPrefs _notifPrefs = const NotificationPrefs();
  bool _notifTypesExpanded = false;
  bool _txExpanded = false;
  String _txTab = 'completed';
  bool _txShowAll = false;
  bool _togglingNewsletter = false;
  bool? _optimisticNewsletter;

  @override
  void initState() {
    super.initState();
    Future.microtask(_loadNotifPrefs);
  }

  Future<void> _loadNotifPrefs() async {
    final prefs = await ref.read(profileServiceProvider).loadNotificationPrefs();
    if (mounted) setState(() => _notifPrefs = prefs);
  }

  Future<void> _saveNotifPrefs(NotificationPrefs next) async {
    setState(() => _notifPrefs = next);
    await ref.read(profileServiceProvider).saveNotificationPrefs(next);
  }

  Future<void> _openAccountInfoModal(String currentName) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => _AccountInfoModal(
        initialName: currentName,
        profileService: ref.read(profileServiceProvider),
        onUpdated: () {
          ref.invalidate(authProvider);
          ref.invalidate(librarySnapshotProvider);
          ref.invalidate(profileNewsletterProvider);
        },
        onAccountDeleted: () {
          ref.invalidate(authProvider);
          if (mounted) context.go('/');
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authProvider);
    final palette = context.asb;

    if (!auth.isLoggedIn) {
      return AsbPullToRefresh(
        onRefresh: () => ref.read(catalogProvider.notifier).refresh(),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.zero,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 72, 24, 96),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'حساب من در نشر اسب',
                    style: TextStyle(
                      fontFamily: AsbFonts.display,
                      fontSize: 23,
                      fontWeight: FontWeight.w700,
                      color: palette.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'برای مدیریت حساب، تراکنش‌ها و کتابخانه وارد شوید یا ثبت‌نام کنید.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontFamily: AsbFonts.primary,
                      color: palette.textMuted,
                      height: 1.7,
                    ),
                  ),
                  const SizedBox(height: 20),
                  FilledButton(
                    onPressed: () => showAsbAuthModal(context),
                    style: FilledButton.styleFrom(
                      backgroundColor: AsbColors.ochre,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 28,
                        vertical: 13,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    child: const Text(
                      'ورود | ثبت‌نام',
                      style: TextStyle(
                        fontFamily: AsbFonts.ui,
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    final user = auth.user!;
    final snapshot =
        ref.watch(librarySnapshotProvider).valueOrNull ?? const LibrarySnapshot();
    final orders =
        ref.watch(profileOrdersProvider).valueOrNull ?? const <UserOrderRecord>[];
    final serverNewsletter =
        ref.watch(profileNewsletterProvider).valueOrNull ?? false;
    final newsletterSubscribed = _optimisticNewsletter ?? serverNewsletter;
    final books = ref.watch(catalogProvider.select((c) => c.books));
    final titleBySlug = {for (final b in books) b.slug: b.title};

    final displayName = auth.displayName;
    final initial =
        displayName.isNotEmpty ? displayName.characters.first : 'ا';
    final phone = user.phone?.trim() ?? '';
    final email = user.email?.trim() ?? '';
    final joinedJalali = PersianUtils.formatJalaliIso(user.createdAt);

    return AsbPullToRefresh(
      onRefresh: () async {
        ref.invalidate(librarySnapshotProvider);
        ref.invalidate(profileOrdersProvider);
        ref.invalidate(profileNewsletterProvider);
        await Future.wait<void>([
          ref.read(catalogProvider.notifier).refresh(),
          ref.read(librarySnapshotProvider.notifier).refresh(),
        ]);
      },
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.zero,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 76),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // 1. `.account-hero` Card
                Container(
                  decoration: BoxDecoration(
                    color: palette.surface,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: palette.border),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Thin top gradient ochre bar
                      Container(
                        height: 3,
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [
                              AsbColors.ochre.withValues(alpha: 0.05),
                              AsbColors.ochre,
                              AsbColors.ochre.withValues(alpha: 0.05),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 10),
                        child: _AccountHeroShelf(),
                      ),
                      // Circular Initial Avatar overlapping shelf bottom right
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 18),
                        child: Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: Transform.translate(
                            offset: const Offset(0, -14),
                            child: Container(
                              width: 56,
                              height: 56,
                              padding: const EdgeInsets.all(3),
                              decoration: BoxDecoration(
                                color: palette.surface,
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: AsbColors.ochre,
                                  width: 1.5,
                                ),
                              ),
                              child: Container(
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: AsbColors.ochre.withValues(alpha: 0.5),
                                    width: 1,
                                  ),
                                ),
                                alignment: Alignment.center,
                                child: Text(
                                  initial,
                                  style: const TextStyle(
                                    fontFamily: AsbFonts.display,
                                    fontSize: 24,
                                    fontWeight: FontWeight.w400,
                                    color: AsbColors.ochre,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(18, 0, 18, 18),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              displayName,
                              style: TextStyle(
                                fontFamily: AsbFonts.display,
                                fontSize: 20.5,
                                fontWeight: FontWeight.w700,
                                color: palette.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 8),
                            if (joinedJalali.isNotEmpty)
                              _IdentityMetaRow(
                                svgIcon: AsbIcons.calendar,
                                value: 'عضو نشر اسب از $joinedJalali',
                              ),
                            if (phone.isNotEmpty)
                              _IdentityMetaRow(
                                svgIcon: AsbIcons.accountPhone,
                                value: PersianUtils.toPersianDigits(
                                  PersianUtils.toLocalIranPhone(phone),
                                ),
                                ltr: true,
                              ),
                            if (email.isNotEmpty)
                              _IdentityMetaRow(
                                svgIcon: AsbIcons.contactMail,
                                value: email,
                                ltr: true,
                              ),
                            const SizedBox(height: 16),

                            // 2x2 Stat Grid (website SVG icons + clickable navigation)
                            GridView.count(
                              crossAxisCount: 2,
                              shrinkWrap: true,
                              physics: const NeverScrollableScrollPhysics(),
                              mainAxisSpacing: 10,
                              crossAxisSpacing: 10,
                              childAspectRatio: 1.55,
                              children: [
                                _ProfileStatBox(
                                  svgIcon: AsbIcons.novel,
                                  value: PersianUtils.toPersianDigits(
                                    snapshot.ownedSlugs.length,
                                  ),
                                  label: 'کتاب‌های من',
                                  onTap: () => context.go('/library?view=books'),
                                ),
                                _ProfileStatBox(
                                  svgIcon: AsbIcons.pencil,
                                  value: PersianUtils.toPersianDigits(
                                    snapshot.totalMarksCount,
                                  ),
                                  label: 'یادداشت و برجسته‌ها',
                                  onTap: () =>
                                      context.go('/library?view=notebook'),
                                ),
                                _ProfileStatBox(
                                  svgIcon: AsbIcons.libTileGifts,
                                  value: PersianUtils.toPersianDigits(
                                    snapshot.totalGiftCount,
                                  ),
                                  label: 'هدیه‌ها',
                                  onTap: () => context.go('/library?view=gifts'),
                                ),
                                _ProfileStatBox(
                                  svgIcon: AsbIcons.commentBubble,
                                  value: PersianUtils.toPersianDigits(
                                    snapshot.myComments.length,
                                  ),
                                  label: 'دیدگاه‌ها',
                                  onTap: () =>
                                      context.go('/library?view=comments'),
                                ),
                              ],
                            ),
                            const SizedBox(height: 16),

                            // Hero Actions Row (compact phone proportions praised by user)
                            Row(
                              children: [
                                Expanded(
                                  child: FilledButton(
                                    onPressed: () =>
                                        _openAccountInfoModal(displayName),
                                    style: FilledButton.styleFrom(
                                      backgroundColor: AsbColors.ochre,
                                      foregroundColor: Colors.white,
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 12,
                                      ),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                    ),
                                    child: const Text(
                                      'اطلاعات حساب',
                                      style: TextStyle(
                                        fontFamily: AsbFonts.ui,
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: OutlinedButton(
                                    onPressed: () => context.go('/library'),
                                    style: OutlinedButton.styleFrom(
                                      foregroundColor: AsbColors.ochre,
                                      side: const BorderSide(
                                        color: AsbColors.ochre,
                                      ),
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 12,
                                      ),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                    ),
                                    child: const Text(
                                      'مشاهده‌ی کتابخانه',
                                      style: TextStyle(
                                        fontFamily: AsbFonts.ui,
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            SizedBox(
                              width: double.infinity,
                              child: OutlinedButton.icon(
                                onPressed: auth.isLoading
                                    ? null
                                    : () => ref
                                        .read(authProvider.notifier)
                                        .signOut(),
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: AsbColors.danger,
                                  side: BorderSide(
                                    color:
                                        AsbColors.danger.withValues(alpha: 0.4),
                                  ),
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 10,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                ),
                                icon: const AsbSvgIcon(
                                  AsbIcons.accountLogout,
                                  size: 16,
                                  color: AsbColors.danger,
                                ),
                                label: const Text(
                                  'خروج از حساب',
                                  style: TextStyle(
                                    fontFamily: AsbFonts.ui,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

                // 2. Grouped Section: حساب
                const SizedBox(height: 22),
                const _SectionCaption(title: 'حساب'),
                const SizedBox(height: 8),
                _GroupedSettingsCard(
                  children: [
                    _SettingsRowTile(
                      svgIcon: AsbIcons.profileOutline,
                      title: 'اطلاعات حساب',
                      onTap: () => _openAccountInfoModal(displayName),
                    ),
                    Divider(height: 1, color: palette.border),
                    _SettingsRowTile(
                      svgIcon: AsbIcons.privacyCreditCard,
                      title: 'تراکنش‌ها',
                      trailingChevronDown: _txExpanded,
                      onTap: () => setState(() => _txExpanded = !_txExpanded),
                    ),
                    if (_txExpanded)
                      _InlineTransactionsPanel(
                        orders: orders,
                        titleBySlug: titleBySlug,
                        activeTab: _txTab,
                        showAll: _txShowAll,
                        onSelectTab: (tab) => setState(() => _txTab = tab),
                        onToggleShowAll: () =>
                            setState(() => _txShowAll = !_txShowAll),
                      ),
                  ],
                ),

                // 3. Grouped Section: اعلان‌ها
                const SizedBox(height: 22),
                const _SectionCaption(title: 'اعلان‌ها'),
                const SizedBox(height: 8),
                _GroupedSettingsCard(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(14, 12, 16, 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              const AsbSvgIcon(
                                AsbIcons.accountBell,
                                size: 20,
                                color: AsbColors.ochre,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'دریافت اعلان‌ها',
                                      style: TextStyle(
                                        fontFamily: AsbFonts.ui,
                                        fontSize: 14,
                                        fontWeight: FontWeight.w500,
                                        color: palette.textPrimary,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      _notifPrefs.enabled
                                          ? 'فعال است.'
                                          : 'غیرفعال است.',
                                      style: TextStyle(
                                        fontFamily: AsbFonts.ui,
                                        fontSize: 12,
                                        color: _notifPrefs.enabled
                                            ? AsbColors.ochre
                                            : palette.textMuted,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Switch(
                                value: _notifPrefs.enabled,
                                activeThumbColor: Colors.white,
                                activeTrackColor: AsbColors.ochre,
                                onChanged: (next) => _saveNotifPrefs(
                                  _notifPrefs.copyWith(enabled: next),
                                ),
                              ),
                            ],
                          ),
                          if (_notifPrefs.enabled) ...[
                            const SizedBox(height: 8),
                            Divider(height: 1, color: palette.border),
                            InkWell(
                              onTap: () => setState(
                                () => _notifTypesExpanded = !_notifTypesExpanded,
                              ),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(vertical: 10),
                                child: Row(
                                  children: [
                                    const AsbSvgIcon(
                                      AsbIcons.accountFilterLines,
                                      size: 18,
                                      color: AsbColors.ochre,
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Text(
                                        'انتخاب نوع اعلان‌ها',
                                        style: TextStyle(
                                          fontFamily: AsbFonts.ui,
                                          fontSize: 13.5,
                                          color: palette.textPrimary,
                                        ),
                                      ),
                                    ),
                                    Text(
                                      _notifPrefs.enabledKindsCount == 4
                                          ? 'همه'
                                          : '${PersianUtils.toPersianDigits(_notifPrefs.enabledKindsCount)} از ۴',
                                      style: TextStyle(
                                        fontFamily: AsbFonts.ui,
                                        fontSize: 12,
                                        color: palette.textMuted,
                                      ),
                                    ),
                                    const SizedBox(width: 4),
                                    AsbSvgIcon(
                                      _notifTypesExpanded
                                          ? AsbIcons.chevronDown
                                          : AsbIcons.chevronLeft,
                                      size: 15,
                                      color: palette.textMuted,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            if (_notifTypesExpanded) ...[
                              _NotifKindToggle(
                                label: 'آثار تازه',
                                value: _notifPrefs.newWorks,
                                onChanged: (v) => _saveNotifPrefs(
                                  _notifPrefs.copyWith(newWorks: v),
                                ),
                              ),
                              _NotifKindToggle(
                                label: 'دیدگاه‌های شما',
                                value: _notifPrefs.comments,
                                onChanged: (v) => _saveNotifPrefs(
                                  _notifPrefs.copyWith(comments: v),
                                ),
                              ),
                              _NotifKindToggle(
                                label: 'خبرهای نشر',
                                value: _notifPrefs.news,
                                onChanged: (v) => _saveNotifPrefs(
                                  _notifPrefs.copyWith(news: v),
                                ),
                              ),
                              _NotifKindToggle(
                                label: 'پیش‌خرید آثار',
                                value: _notifPrefs.preorder,
                                onChanged: (v) => _saveNotifPrefs(
                                  _notifPrefs.copyWith(preorder: v),
                                ),
                              ),
                            ],
                          ],
                        ],
                      ),
                    ),
                    Divider(height: 1, color: palette.border),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(14, 10, 16, 10),
                      child: Row(
                        children: [
                          const AsbSvgIcon(
                            AsbIcons.contactMail,
                            size: 20,
                            color: AsbColors.ochre,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: email.isEmpty
                                ? Text(
                                    'خبرنامه — برای استفاده ابتدا در اطلاعات حساب ایمیل خود را اضافه کنید.',
                                    style: TextStyle(
                                      fontFamily: AsbFonts.ui,
                                      fontSize: 12.5,
                                      color: palette.textMuted,
                                    ),
                                  )
                                : Wrap(
                                    crossAxisAlignment:
                                        WrapCrossAlignment.center,
                                    spacing: 6,
                                    children: [
                                      Text(
                                        'خبرنامه',
                                        style: TextStyle(
                                          fontFamily: AsbFonts.ui,
                                          fontSize: 14,
                                          fontWeight: FontWeight.w500,
                                          color: palette.textPrimary,
                                        ),
                                      ),
                                      Text(
                                        newsletterSubscribed
                                            ? '(شما عضو خبرنامه هستید)'
                                            : '(شما عضو خبرنامه نیستید)',
                                        style: TextStyle(
                                          fontFamily: AsbFonts.ui,
                                          fontSize: 12,
                                          color: newsletterSubscribed
                                              ? AsbColors.ochre
                                              : palette.textMuted,
                                        ),
                                      ),
                                    ],
                                  ),
                          ),
                          if (email.isNotEmpty)
                            Switch(
                              value: newsletterSubscribed,
                              activeThumbColor: Colors.white,
                              activeTrackColor: AsbColors.ochre,
                              onChanged: _togglingNewsletter
                                  ? null
                                  : (next) async {
                                      setState(() {
                                        _togglingNewsletter = true;
                                        _optimisticNewsletter = next;
                                      });
                                      final messenger =
                                          ScaffoldMessenger.of(context);
                                      try {
                                        final updated = await ref
                                            .read(profileServiceProvider)
                                            .toggleNewsletter(next);
                                        if (mounted) {
                                          setState(() =>
                                              _optimisticNewsletter = updated);
                                          ref.invalidate(
                                            profileNewsletterProvider,
                                          );
                                          messenger.showSnackBar(
                                            SnackBar(
                                              behavior:
                                                  SnackBarBehavior.floating,
                                              content: Text(
                                                updated
                                                    ? 'عضو خبرنامه شدید. سپاسگزاریم.'
                                                    : 'عضویت شما لغو شد.',
                                                style: const TextStyle(
                                                  fontFamily: AsbFonts.ui,
                                                ),
                                              ),
                                            ),
                                          );
                                        }
                                      } catch (_) {
                                        if (mounted) {
                                          setState(
                                            () => _optimisticNewsletter = null,
                                          );
                                          messenger.showSnackBar(
                                            const SnackBar(
                                              behavior:
                                                  SnackBarBehavior.floating,
                                              content: Text(
                                                'انجام نشد. لطفاً دوباره تلاش کنید.',
                                                style: TextStyle(
                                                  fontFamily: AsbFonts.ui,
                                                ),
                                              ),
                                            ),
                                          );
                                        }
                                      } finally {
                                        if (mounted) {
                                          setState(
                                            () => _togglingNewsletter = false,
                                          );
                                        }
                                      }
                                    },
                            ),
                        ],
                      ),
                    ),
                  ],
                ),

                // 4. Grouped Section: نشر اسب (exact 3 rows matching step_14_shot_1.png)
                const SizedBox(height: 22),
                const _SectionCaption(title: 'نشر اسب'),
                const SizedBox(height: 8),
                _GroupedSettingsCard(
                  children: [
                    _SettingsRowTile(
                      svgIcon: AsbIcons.heart,
                      title: 'حمایت',
                      onTap: () => context.push('/support'),
                    ),
                    Divider(height: 1, color: palette.border),
                    _SettingsRowTile(
                      svgIcon: AsbIcons.contactHeadset,
                      title: 'ارتباط با ما',
                      onTap: () => context.push('/contact'),
                    ),
                    Divider(height: 1, color: palette.border),
                    _SettingsRowTile(
                      svgIcon: AsbIcons.privacyShield,
                      title: 'حریم خصوصی',
                      onTap: () => context.push('/privacy'),
                    ),
                  ],
                ),
                const SizedBox(height: 22),
                Text(
                  'نسخه‌ی $kCurrentAppVersionLabel',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: AsbFonts.ui,
                    fontSize: 12,
                    color: palette.textSecondary,
                  ),
                ),
                Consumer(
                  builder: (context, ref, _) {
                    final update = ref.watch(availableUpdateProvider).valueOrNull;
                    if (update == null) return const SizedBox.shrink();
                    return Center(
                      child: TextButton.icon(
                        onPressed: () async {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              behavior: SnackBarBehavior.floating,
                              content: Text(
                                'در حال دریافت نسخه‌ی جدید…',
                                style: TextStyle(fontFamily: AsbFonts.ui),
                              ),
                            ),
                          );
                          final err = await ref
                              .read(updateServiceProvider)
                              .installUpdate(update);
                          if (err != null && context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                behavior: SnackBarBehavior.floating,
                                content: Text(
                                  err,
                                  style: const TextStyle(fontFamily: AsbFonts.ui),
                                ),
                              ),
                            );
                          }
                        },
                        icon: const Icon(
                          Icons.download_rounded,
                          size: 16,
                          color: AsbColors.ochre,
                        ),
                        label: Text(
                          'نسخه‌ی جدیدی در دسترس است (${PersianUtils.toPersianDigits(update.versionName)})',
                          style: const TextStyle(
                            fontFamily: AsbFonts.ui,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: AsbColors.ochre,
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _NotifKindToggle extends StatelessWidget {
  const _NotifKindToggle({
    required this.label,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontFamily: AsbFonts.ui,
                fontSize: 13,
                color: palette.textSecondary,
              ),
            ),
          ),
          Switch(
            value: value,
            activeThumbColor: Colors.white,
            activeTrackColor: AsbColors.ochre,
            onChanged: onChanged,
          ),
        ],
      ),
    );
  }
}

class _InlineTransactionsPanel extends StatelessWidget {
  const _InlineTransactionsPanel({
    required this.orders,
    required this.titleBySlug,
    required this.activeTab,
    required this.showAll,
    required this.onSelectTab,
    required this.onToggleShowAll,
  });

  final List<UserOrderRecord> orders;
  final Map<String, String> titleBySlug;
  final String activeTab;
  final bool showAll;
  final ValueChanged<String> onSelectTab;
  final VoidCallback onToggleShowAll;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    final groups = [
      (
        key: 'completed',
        label: 'پرداخت موفق',
        items: orders.where((o) => o.groupKey == 'completed').toList(),
      ),
      (
        key: 'pending',
        label: 'در انتظار پرداخت',
        items: orders.where((o) => o.groupKey == 'pending').toList(),
      ),
      (
        key: 'closed',
        label: 'ناموفق و منقضی‌شده',
        items: orders.where((o) => o.groupKey == 'closed').toList(),
      ),
    ];
    final current = groups.firstWhere(
      (g) => g.key == activeTab,
      orElse: () => groups.first,
    );
    final shown =
        showAll ? current.items : current.items.take(3).toList(growable: false);

    return Container(
      decoration: BoxDecoration(
        color: palette.body.withValues(alpha: 0.55),
        border: Border(top: BorderSide(color: palette.border)),
      ),
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final g in groups) ...[
                  ChoiceChip(
                    label: Text(
                      '${g.label} ${PersianUtils.toPersianDigits(g.items.length)}',
                      style: TextStyle(
                        fontFamily: AsbFonts.ui,
                        fontSize: 11.5,
                        color: g.key == activeTab
                            ? AsbColors.ochre
                            : palette.textSecondary,
                      ),
                    ),
                    selected: g.key == activeTab,
                    selectedColor: AsbColors.ochre.withValues(alpha: 0.14),
                    side: BorderSide(
                      color:
                          g.key == activeTab ? AsbColors.ochre : palette.border,
                    ),
                    onSelected: (_) => onSelectTab(g.key),
                  ),
                  const SizedBox(width: 6),
                ],
              ],
            ),
          ),
          const SizedBox(height: 10),
          if (orders.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text(
                'هنوز تراکنشی ندارید.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: AsbFonts.ui,
                  fontSize: 12.5,
                  color: palette.textMuted,
                ),
              ),
            )
          else if (shown.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text(
                'تراکنشی در این دسته نیست.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: AsbFonts.ui,
                  fontSize: 12.5,
                  color: palette.textMuted,
                ),
              ),
            )
          else ...[
            for (var i = 0; i < shown.length; i++) ...[
              if (i > 0) const SizedBox(height: 8),
              _TransactionItemCard(
                order: shown[i],
                titleBySlug: titleBySlug,
              ),
            ],
            if (current.items.length > 3) ...[
              const SizedBox(height: 8),
              Center(
                child: TextButton.icon(
                  onPressed: onToggleShowAll,
                  icon: Icon(
                    showAll
                        ? Icons.keyboard_arrow_up_rounded
                        : Icons.keyboard_arrow_down_rounded,
                    size: 18,
                    color: AsbColors.ochre,
                  ),
                  label: Text(
                    showAll ? 'بستن' : 'نمایش همه‌ی تراکنش‌ها',
                    style: const TextStyle(
                      fontFamily: AsbFonts.ui,
                      fontSize: 12.5,
                      color: AsbColors.ochre,
                    ),
                  ),
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }
}

class _TransactionItemCard extends StatelessWidget {
  const _TransactionItemCard({
    required this.order,
    required this.titleBySlug,
  });

  final UserOrderRecord order;
  final Map<String, String> titleBySlug;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    final titles = [
      for (final s in order.slugs) titleBySlug[s] ?? s,
    ].join('، ');
    final workTitle = titles.isNotEmpty ? titles : 'خرید';
    final pDate = PersianUtils.formatJalaliIso(order.createdAt);

    return Container(
      padding: const EdgeInsets.all(11),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: palette.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  workTitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: AsbFonts.primary,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: palette.textPrimary,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: order.groupKey == 'completed'
                      ? palette.badgeFreeBg
                      : AsbColors.ochre.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  order.statusLabel,
                  style: TextStyle(
                    fontFamily: AsbFonts.ui,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: order.groupKey == 'completed'
                        ? palette.badgeFree
                        : AsbColors.ochre,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              InkWell(
                onTap: () {
                  Clipboard.setData(ClipboardData(text: order.orderCode));
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      behavior: SnackBarBehavior.floating,
                      content: Text(
                        'کد پیگیری کپی شد.',
                        style: TextStyle(fontFamily: AsbFonts.ui),
                      ),
                    ),
                  );
                },
                borderRadius: BorderRadius.circular(6),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      order.orderCode,
                      textDirection: TextDirection.ltr,
                      style: TextStyle(
                        fontFamily: AsbFonts.ui,
                        fontSize: 11.5,
                        color: palette.textMuted,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Icon(
                      Icons.copy_rounded,
                      size: 13,
                      color: palette.textMuted,
                    ),
                  ],
                ),
              ),
              const Spacer(),
              Text(
                '${PersianUtils.formatToman(order.totalAmount)}${pDate.isNotEmpty ? ' · $pDate' : ''}',
                style: TextStyle(
                  fontFamily: AsbFonts.ui,
                  fontSize: 11.5,
                  color: palette.textSecondary,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Full 1:1 `اطلاعات حساب` bottom sheet matching `profile_template.html:513-644`:
/// Name edit, Email add/change with OTP, Phone add/change with OTP, Delete Account.
class _AccountInfoModal extends StatefulWidget {
  const _AccountInfoModal({
    required this.initialName,
    required this.profileService,
    required this.onUpdated,
    required this.onAccountDeleted,
  });

  final String initialName;
  final ProfileService profileService;
  final VoidCallback onUpdated;
  final VoidCallback onAccountDeleted;

  @override
  State<_AccountInfoModal> createState() => _AccountInfoModalState();
}

class _AccountInfoModalState extends State<_AccountInfoModal> {
  late final TextEditingController _nameCtrl;
  final _emailCtrl = TextEditingController();
  final _emailOtpCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _phoneOtpCtrl = TextEditingController();

  bool _savingName = false;
  bool _editingEmail = false;
  bool _awaitingEmailOtp = false;
  bool _emailBusy = false;
  String? _emailMsg;

  bool _editingPhone = false;
  bool _awaitingPhoneOtp = false;
  bool _phoneBusy = false;
  String? _pendingPhone;
  String? _phoneMsg;

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(text: widget.initialName);
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _emailCtrl.dispose();
    _emailOtpCtrl.dispose();
    _phoneCtrl.dispose();
    _phoneOtpCtrl.dispose();
    super.dispose();
  }

  Future<void> _saveName() async {
    final name = _nameCtrl.text.trim();
    if (name.isEmpty || _savingName) return;
    setState(() => _savingName = true);
    try {
      await widget.profileService.updateDisplayName(name);
      widget.onUpdated();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text(
              'نام شما به‌روزرسانی شد.',
              style: TextStyle(fontFamily: AsbFonts.ui),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _savingName = false);
    }
  }

  Future<void> _openDeleteDialog() async {
    final confirmCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) => Directionality(
          textDirection: TextDirection.rtl,
          child: AlertDialog(
            title: const Text(
              'حذف حساب کاربری',
              style: TextStyle(
                fontFamily: AsbFonts.display,
                fontSize: 20,
                color: AsbColors.danger,
              ),
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'با حذف حساب، کتابخانه، یادداشت‌ها و اطلاعات شما برای همیشه پاک می‌شوند. برای تأیید، واژه‌ی «حذف» را بنویسید:',
                  style: TextStyle(fontFamily: AsbFonts.primary, height: 1.7),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: confirmCtrl,
                  onChanged: (_) => setDlgState(() {}),
                  decoration: const InputDecoration(
                    hintText: 'حذف',
                    border: OutlineInputBorder(),
                  ),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(false),
                child: const Text('انصراف'),
              ),
              FilledButton(
                onPressed: confirmCtrl.text.trim() == 'حذف'
                    ? () => Navigator.of(ctx).pop(true)
                    : null,
                style: FilledButton.styleFrom(
                  backgroundColor: AsbColors.danger,
                  foregroundColor: Colors.white,
                ),
                child: const Text('حذف همیشگی حساب'),
              ),
            ],
          ),
        ),
      ),
    );
    confirmCtrl.dispose();
    if (ok != true || !mounted) return;
    try {
      await widget.profileService.deleteOwnAccount();
      if (!mounted) return;
      Navigator.of(context).pop();
      widget.onAccountDeleted();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text(
              'حذف حساب انجام نشد. لطفاً دوباره تلاش کنید.',
              style: TextStyle(fontFamily: AsbFonts.ui),
            ),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    final user = widget.profileService.supabase?.auth.currentUser;
    final currentEmail = user?.email?.trim() ?? '';
    final currentPhone = user?.phone?.trim() ?? '';

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Container(
        decoration: BoxDecoration(
          color: palette.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
        ),
        padding: EdgeInsets.fromLTRB(
          18,
          12,
          18,
          MediaQuery.viewInsetsOf(context).bottom +
              MediaQuery.viewPaddingOf(context).bottom +
              18,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                    color: palette.border,
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'اطلاعات حساب',
                      style: TextStyle(
                        fontFamily: AsbFonts.display,
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                        color: palette.textPrimary,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _nameCtrl,
                decoration: const InputDecoration(
                  labelText: 'نام و نام خانوادگی',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 10),
              FilledButton(
                onPressed: _savingName ? null : _saveName,
                style: FilledButton.styleFrom(
                  backgroundColor: AsbColors.ochre,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                ),
                child: Text(_savingName ? 'در حال ذخیره…' : 'ذخیره'),
              ),
              const SizedBox(height: 16),
              Divider(height: 1, color: palette.border),
              const SizedBox(height: 14),

              // Email row / OTP link
              Row(
                children: [
                  const AsbSvgIcon(
                    AsbIcons.contactMail,
                    size: 18,
                    color: AsbColors.ochre,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      currentEmail.isNotEmpty
                          ? currentEmail
                          : 'ایمیل ثبت نشده است',
                      textDirection: currentEmail.isNotEmpty
                          ? TextDirection.ltr
                          : TextDirection.rtl,
                      textAlign: TextAlign.right,
                      style: TextStyle(
                        fontFamily: AsbFonts.ui,
                        fontSize: 13.5,
                        color: palette.textPrimary,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: () => setState(() {
                      _editingEmail = !_editingEmail;
                      _awaitingEmailOtp = false;
                      _emailMsg = null;
                    }),
                    child: Text(
                      currentEmail.isNotEmpty ? 'تغییر ایمیل' : 'افزودن ایمیل',
                      style: const TextStyle(color: AsbColors.ochre),
                    ),
                  ),
                ],
              ),
              if (_editingEmail) ...[
                const SizedBox(height: 8),
                if (!_awaitingEmailOtp) ...[
                  TextField(
                    controller: _emailCtrl,
                    keyboardType: TextInputType.emailAddress,
                    textDirection: TextDirection.ltr,
                    decoration: const InputDecoration(
                      hintText: 'name@example.com',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton(
                    onPressed: _emailBusy
                        ? null
                        : () async {
                            setState(() {
                              _emailBusy = true;
                              _emailMsg = null;
                            });
                            final err = await widget.profileService
                                .requestEmailChange(_emailCtrl.text);
                            if (mounted) {
                              setState(() {
                                _emailBusy = false;
                                if (err == null) {
                                  _awaitingEmailOtp = true;
                                  _emailMsg = 'کد تأیید به ایمیل ارسال شد.';
                                } else {
                                  _emailMsg = err;
                                }
                              });
                            }
                          },
                    child: Text(_emailBusy ? 'در حال ارسال…' : 'ارسال کد تأیید'),
                  ),
                ] else ...[
                  TextField(
                    controller: _emailOtpCtrl,
                    keyboardType: TextInputType.number,
                    textDirection: TextDirection.ltr,
                    decoration: const InputDecoration(
                      labelText: 'کد تأیید ایمیل',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 8),
                  FilledButton(
                    onPressed: _emailBusy
                        ? null
                        : () async {
                            setState(() => _emailBusy = true);
                            final err = await widget.profileService
                                .verifyEmailChange(
                              _emailCtrl.text,
                              _emailOtpCtrl.text,
                            );
                            if (mounted) {
                              setState(() {
                                _emailBusy = false;
                                if (err == null) {
                                  _editingEmail = false;
                                  _awaitingEmailOtp = false;
                                  _emailMsg = 'ایمیل شما ثبت شد.';
                                  widget.onUpdated();
                                } else {
                                  _emailMsg = err;
                                }
                              });
                            }
                          },
                    child: const Text('تأیید ایمیل'),
                  ),
                ],
                if (_emailMsg != null) ...[
                  const SizedBox(height: 6),
                  Text(
                    _emailMsg!,
                    style: TextStyle(
                      fontFamily: AsbFonts.ui,
                      fontSize: 12,
                      color: palette.textSecondary,
                    ),
                  ),
                ],
              ],
              const SizedBox(height: 10),

              // Phone row / OTP link
              Row(
                children: [
                  const AsbSvgIcon(
                    AsbIcons.accountPhone,
                    size: 18,
                    color: AsbColors.ochre,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      currentPhone.isNotEmpty
                          ? PersianUtils.toPersianDigits(
                              PersianUtils.toLocalIranPhone(currentPhone),
                            )
                          : 'شماره‌ی همراه ثبت نشده است',
                      textDirection: currentPhone.isNotEmpty
                          ? TextDirection.ltr
                          : TextDirection.rtl,
                      textAlign: TextAlign.right,
                      style: TextStyle(
                        fontFamily: AsbFonts.ui,
                        fontSize: 13.5,
                        color: palette.textPrimary,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: () => setState(() {
                      _editingPhone = !_editingPhone;
                      _awaitingPhoneOtp = false;
                      _phoneMsg = null;
                    }),
                    child: Text(
                      currentPhone.isNotEmpty ? 'تغییر شماره' : 'افزودن شماره',
                      style: const TextStyle(color: AsbColors.ochre),
                    ),
                  ),
                ],
              ),
              if (_editingPhone) ...[
                const SizedBox(height: 8),
                if (!_awaitingPhoneOtp) ...[
                  TextField(
                    controller: _phoneCtrl,
                    keyboardType: TextInputType.phone,
                    textDirection: TextDirection.ltr,
                    decoration: const InputDecoration(
                      hintText: '09XXXXXXXXX',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton(
                    onPressed: _phoneBusy
                        ? null
                        : () async {
                            setState(() {
                              _phoneBusy = true;
                              _phoneMsg = null;
                            });
                            final res = await widget.profileService
                                .requestPhoneChange(_phoneCtrl.text);
                            if (mounted) {
                              setState(() {
                                _phoneBusy = false;
                                if (res.error == null &&
                                    res.normalizedPhone != null) {
                                  _pendingPhone = res.normalizedPhone;
                                  _awaitingPhoneOtp = true;
                                  _phoneMsg = 'کد تأیید پیامک شد.';
                                } else {
                                  _phoneMsg = res.error;
                                }
                              });
                            }
                          },
                    child: Text(_phoneBusy ? 'در حال ارسال…' : 'ارسال کد پیامکی'),
                  ),
                ] else ...[
                  TextField(
                    controller: _phoneOtpCtrl,
                    keyboardType: TextInputType.number,
                    textDirection: TextDirection.ltr,
                    decoration: const InputDecoration(
                      labelText: 'کد تأیید پیامکی',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 8),
                  FilledButton(
                    onPressed: _phoneBusy || _pendingPhone == null
                        ? null
                        : () async {
                            setState(() => _phoneBusy = true);
                            final err = await widget.profileService
                                .verifyPhoneChange(
                              _pendingPhone!,
                              _phoneOtpCtrl.text,
                            );
                            if (mounted) {
                              setState(() {
                                _phoneBusy = false;
                                if (err == null) {
                                  _editingPhone = false;
                                  _awaitingPhoneOtp = false;
                                  _phoneMsg = 'شماره‌ی همراه ثبت شد.';
                                  widget.onUpdated();
                                } else {
                                  _phoneMsg = err;
                                }
                              });
                            }
                          },
                    child: const Text('تأیید شماره'),
                  ),
                ],
                if (_phoneMsg != null) ...[
                  const SizedBox(height: 6),
                  Text(
                    _phoneMsg!,
                    style: TextStyle(
                      fontFamily: AsbFonts.ui,
                      fontSize: 12,
                      color: palette.textSecondary,
                    ),
                  ),
                ],
              ],
              const SizedBox(height: 14),
              Divider(height: 1, color: palette.border),
              const SizedBox(height: 10),
              OutlinedButton(
                onPressed: _openDeleteDialog,
                style: OutlinedButton.styleFrom(
                  foregroundColor: AsbColors.danger,
                  side: BorderSide(
                    color: AsbColors.danger.withValues(alpha: 0.45),
                  ),
                  padding: const EdgeInsets.symmetric(vertical: 11),
                ),
                child: const Text('حذف حساب کاربری'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Line-art bookshelf + potted plants SVG with a live Persian digital clock
/// positioned inside the SVG clock screen (`viewBox="0 88 600 146"`).
class _AccountHeroShelf extends StatefulWidget {
  const _AccountHeroShelf();

  @override
  State<_AccountHeroShelf> createState() => _AccountHeroShelfState();
}

class _AccountHeroShelfState extends State<_AccountHeroShelf> {
  late DateTime _now;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _now = DateTime.now();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _now = DateTime.now());
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final screenBg = isDark ? const Color(0xFF0F0E0A) : const Color(0xFF2A2418);
    final lineColor = isDark ? const Color(0xFFD9A21B) : const Color(0xFFC28A00);
    final softColor = isDark ? const Color(0xFF7A5F1B) : const Color(0xFFE2C777);
    const glowColor = Color(0xFFFFC83D);

    final hh = _now.hour.toString().padLeft(2, '0');
    final mm = _now.minute.toString().padLeft(2, '0');
    final timeStr = PersianUtils.toPersianDigits('$hh:$mm');
    final secFraction = (_now.second / 59.0).clamp(0.0, 1.0);

    return AspectRatio(
      aspectRatio: 600 / 146,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final w = constraints.maxWidth;
          final h = constraints.maxHeight;
          return Stack(
            children: [
              Positioned.fill(
                child: SvgPicture.asset(
                  'assets/images/profile_shelf.svg',
                  fit: BoxFit.contain,
                ),
              ),
              Positioned(
                left: w * (266 / 600),
                top: h * ((181 - 88) / 146),
                width: w * (68 / 600),
                height: h * (27 / 146),
                child: Container(
                  decoration: BoxDecoration(
                    color: screenBg,
                    borderRadius: BorderRadius.circular(w * (6.5 / 600)),
                    border: Border.all(
                      color: lineColor,
                      width: (w * (1.6 / 600)).clamp(1.0, 2.0),
                    ),
                  ),
                  alignment: Alignment.center,
                  padding: EdgeInsets.symmetric(horizontal: w * (4 / 600)),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Directionality(
                      textDirection: TextDirection.ltr,
                      child: Text(
                        timeStr,
                        style: const TextStyle(
                          fontFamily: AsbFonts.ui,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: glowColor,
                          letterSpacing: 1.2,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(
                left: w * (270 / 600),
                top: h * ((213 - 88) / 146),
                width: w * (60 / 600),
                height: h * (2 / 146),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Stack(
                    children: [
                      Container(
                        width: w * (60 / 600),
                        height: h * (2 / 146),
                        decoration: BoxDecoration(
                          color: softColor,
                          borderRadius: BorderRadius.circular(1),
                        ),
                      ),
                      Container(
                        width: w * (60 / 600) * secFraction,
                        height: h * (2 / 146),
                        decoration: BoxDecoration(
                          color: glowColor,
                          borderRadius: BorderRadius.circular(1),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _IdentityMetaRow extends StatelessWidget {
  const _IdentityMetaRow({
    required this.svgIcon,
    required this.value,
    this.ltr = false,
  });

  final String svgIcon;
  final String value;
  final bool ltr;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        children: [
          AsbSvgIcon(svgIcon, size: 15, color: AsbColors.ochre),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              value,
              textDirection: ltr ? TextDirection.ltr : null,
              textAlign: ltr ? TextAlign.right : null,
              style: TextStyle(
                fontFamily: AsbFonts.primary,
                fontSize: 12.8,
                color: palette.textSecondary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ProfileStatBox extends StatelessWidget {
  const _ProfileStatBox({
    required this.svgIcon,
    required this.value,
    required this.label,
    required this.onTap,
  });

  final String svgIcon;
  final String value;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    return Material(
      color: palette.body.withValues(alpha: 0.65),
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: palette.border),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              AsbSvgIcon(svgIcon, size: 19, color: AsbColors.ochre),
              const SizedBox(height: 4),
              Text(
                value,
                style: TextStyle(
                  fontFamily: AsbFonts.display,
                  fontSize: 21,
                  fontWeight: FontWeight.w700,
                  color: palette.textPrimary,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: AsbFonts.ui,
                  fontSize: 11.8,
                  color: palette.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SectionCaption extends StatelessWidget {
  const _SectionCaption({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Text(
        title,
        style: TextStyle(
          fontFamily: AsbFonts.ui,
          fontSize: 12.8,
          fontWeight: FontWeight.w600,
          color: palette.textMuted,
        ),
      ),
    );
  }
}

class _GroupedSettingsCard extends StatelessWidget {
  const _GroupedSettingsCard({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    return Material(
      color: palette.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: palette.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(children: children),
    );
  }
}

class _SettingsRowTile extends StatelessWidget {
  const _SettingsRowTile({
    required this.svgIcon,
    required this.title,
    required this.onTap,
    this.trailingChevronDown,
  });

  final String svgIcon;
  final String title;
  final VoidCallback onTap;
  final bool? trailingChevronDown;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    return ListTile(
      leading: AsbSvgIcon(svgIcon, size: 20, color: AsbColors.ochre),
      title: Text(
        title,
        style: TextStyle(
          fontFamily: AsbFonts.ui,
          fontSize: 14,
          fontWeight: FontWeight.w500,
          color: palette.textPrimary,
        ),
      ),
      trailing: AsbSvgIcon(
        trailingChevronDown == true
            ? AsbIcons.chevronDown
            : AsbIcons.chevronLeft,
        size: 16,
        color: palette.textMuted,
      ),
      onTap: onTap,
    );
  }
}
