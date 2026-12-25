import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import '../shell/desktop_top_bar.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/providers/catalog_providers.dart';
import '../../core/services/push_notification_service.dart';
import '../../core/services/update_service.dart';
import '../../core/theme/asb_tokens.dart';
import '../../core/utils/persian_utils.dart';
import '../../core/utils/platform_utils.dart';
import '../../shared/widgets/asb_adaptive_sheet.dart';
import '../../shared/widgets/asb_confirm_dialog.dart';
import '../../shared/widgets/asb_feedback_sheet.dart';
import '../../shared/widgets/asb_icons.dart';
import '../../shared/widgets/asb_pull_to_refresh.dart';
import '../../shared/widgets/asb_reading_lamp.dart';
import '../../shared/widgets/asb_support_animations.dart';
import '../../shared/widgets/asb_text_context_menu.dart';
import '../../shared/widgets/asb_toast.dart';
import '../../shared/widgets/persian_input_formatters.dart';
import '../auth/auth_modal.dart';
import '../auth/auth_provider.dart';
import '../auth/onboarding_modals.dart';
import '../home/widgets/free_week_widgets.dart';
import '../library/library_service.dart';
import '../library/library_tab_screen.dart';
import '../library/widgets/library_notebook_view.dart';
import '../shell/main_shell.dart';
import 'profile_service.dart';

class ProfileTabScreen extends ConsumerStatefulWidget {
  const ProfileTabScreen({super.key});

  @override
  ConsumerState<ProfileTabScreen> createState() => _ProfileTabScreenState();
}

class _ProfileTabScreenState extends ConsumerState<ProfileTabScreen> {
  static final Set<String> _profilePromptedUsers = <String>{};
  final _scrollController = ScrollController();
  PushNotificationService? _pushService;
  NotificationPrefs _notifPrefs = const NotificationPrefs();
  bool _notifTypesExpanded = false;
  bool _notifBusy = false;
  int _navSeq = 0;

  void _openLibraryView(
    LibraryView view, {
    NotebookFilter? filter,
    required String route,
  }) {
    _navSeq += 1;
    ref.read(libraryNavigationCommandProvider.notifier).state = (
      view: view,
      filter: filter,
      seq: _navSeq,
    );
    context.go(route);
  }
  bool _txExpanded = false;
  String? _txTab;
  bool _txShowAll = false;
  bool _togglingNewsletter = false;
  bool? _optimisticNewsletter;

  @override
  void initState() {
    super.initState();
    final push = ref.read(pushNotificationServiceProvider);
    _pushService = push;
    push.prefsListenable.addListener(_onPushPrefsChanged);
    Future.microtask(_loadNotifPrefs);
  }

  @override
  void dispose() {
    _pushService?.prefsListenable.removeListener(_onPushPrefsChanged);
    _scrollController.dispose();
    super.dispose();
  }

  void _onPushPrefsChanged() {
    final next = _pushService?.prefsListenable.value;
    if (next != null && mounted) {
      setState(() => _notifPrefs = next);
    }
  }

  Future<void> _loadNotifPrefs() async {
    final push = ref.read(pushNotificationServiceProvider);
    final cached = await push.loadCachedPrefs();
    if (mounted) setState(() => _notifPrefs = cached);
    final remote = await push.fetchRemoteState();
    if (remote != null && mounted) {
      setState(() => _notifPrefs = remote);
    }
  }

  void _showPushSnack(String msg, {bool isError = false}) {
    if (!mounted || msg.isEmpty) return;
    showAsbToast(context, msg, isError: isError);
  }

  Future<void> _toggleMasterNotifications(bool goingOn) async {
    if (_notifBusy) return;
    setState(() => _notifBusy = true);
    final push = ref.read(pushNotificationServiceProvider);
    final res = goingOn
        ? await push.subscribe(current: _notifPrefs)
        : await push.unsubscribe(current: _notifPrefs);
    final remote = await push.fetchRemoteState();
    if (!mounted) return;
    setState(() {
      _notifBusy = false;
      if (remote != null) {
        _notifPrefs = remote;
      } else if (res.ok) {
        _notifPrefs = _notifPrefs.copyWith(enabled: goingOn);
      }
    });
    _showPushSnack(res.message, isError: !res.ok);
  }

  Future<void> _toggleChannelNotification(
    String channelKey,
    bool goingOn,
  ) async {
    if (_notifBusy || !_notifPrefs.enabled) return;
    final prev = _notifPrefs;
    final optimistic = switch (channelKey) {
      'newWorks' => prev.copyWith(newWorks: goingOn),
      'comments' => prev.copyWith(comments: goingOn),
      'news' => prev.copyWith(news: goingOn),
      'preorder' => prev.copyWith(preorder: goingOn),
      _ => prev,
    };
    setState(() => _notifPrefs = optimistic);
    final res = await ref.read(pushNotificationServiceProvider).updateChannelPref(
          current: prev,
          channelKey: channelKey,
          enabled: goingOn,
        );
    if (!mounted) return;
    if (!res.ok) {
      setState(() => _notifPrefs = prev);
      _showPushSnack(res.message, isError: true);
    } else {
      _showPushSnack(res.message);
    }
  }

  Future<void> _confirmSignOut() async {
    final confirmed = await showAsbConfirmDialog(
      context,
      message: 'از حساب خود خارج می‌شوید؟',
    );
    if (confirmed == true && mounted) {
      final container = ProviderScope.containerOf(context, listen: false);
      final push = container.read(pushNotificationServiceProvider);
      final authNotifier = container.read(authProvider.notifier);
      context.go('/');
      await Future<void>.delayed(const Duration(milliseconds: 50));
      try {
        await push.unsubscribe(silent: true).timeout(const Duration(seconds: 2));
      } catch (_) {}
      await authNotifier.signOut();
      container.invalidate(librarySnapshotProvider);
      container.invalidate(profileOrdersProvider);
      container.invalidate(profileNewsletterProvider);
    }
  }

  Future<void> _openAccountInfoModal(String currentName) async {
    await showAsbAdaptiveSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      desktopMaxWidth: 460.0,
      barrierColor: Colors.black.withValues(alpha: 0.55),
      builder: (ctx) => _AccountInfoModal(
        initialName: currentName,
        profileService: ref.read(profileServiceProvider),
        onUpdated: () {
          ref.invalidate(authProvider);
          ref.invalidate(librarySnapshotProvider);
          ref.invalidate(profileNewsletterProvider);
        },
        onAccountDeleted: () {
          final container = ProviderScope.containerOf(context, listen: false);
          if (mounted) context.go('/');
          container.invalidate(authProvider);
          container.invalidate(librarySnapshotProvider);
          container.invalidate(profileOrdersProvider);
          container.invalidate(profileNewsletterProvider);
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<int>(tabScrollToTopTickProvider(4), (prev, next) {
      if (prev != next &&
          _scrollController.hasClients &&
          _scrollController.offset > 0) {
        _scrollController.animateTo(
          0,
          duration: const Duration(milliseconds: 380),
          curve: Curves.easeOutCubic,
        );
      }
    });
    ref.listen<AsbAuthState>(authProvider, (prev, next) {
      if (prev?.user?.id != next.user?.id) {
        _loadNotifPrefs();
      }
    });
    final auth = ref.watch(authProvider);
    final palette = context.asb;
    const double bottomInset = AsbSpacing.screenBottomClearance;

    if (!auth.isLoggedIn) {
      return AsbPullToRefresh(
        onRefresh: () => ref.read(catalogProvider.notifier).refresh(),
        child: ListView(
          controller: _scrollController,
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.zero,
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(
                asbCenteredHorizontalPadding(
                  MediaQuery.sizeOf(context).width,
                  maxWidth: 900,
                  minPadding: MediaQuery.sizeOf(context).width >= 768 ? 20 : 16,
                ),
                asbPageTopPadding(context, mobile: 72, desktop: 72),
                asbCenteredHorizontalPadding(
                  MediaQuery.sizeOf(context).width,
                  maxWidth: 900,
                  minPadding: MediaQuery.sizeOf(context).width >= 768 ? 20 : 16,
                ),
                AsbSpacing.screenBottomClearance,
              ),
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
                    'برای مدیریت حساب، تراکنش‌ها و کتاب‌خانه وارد شوید یا ثبت‌نام کنید.',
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
                  const SizedBox(height: 14),
                  TextButton.icon(
                    onPressed: () => showAsbFeedbackSheet(
                      context,
                      ref,
                      currentRoute: '/profile',
                    ),
                    icon: AsbSvgIcon(
                      AsbIcons.flag,
                      size: 16,
                      color: palette.textSecondary,
                    ),
                    label: Text(
                      'پیشنهاد شما و گزارش مشکل',
                      style: TextStyle(
                        fontFamily: AsbFonts.ui,
                        fontSize: 13.5,
                        color: palette.textSecondary,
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
    if (!asbHasDisplayName(user.userMetadata) &&
        !_profilePromptedUsers.contains(user.id) &&
        !ref.read(asbOnboardingBusyProvider)) {
      _profilePromptedUsers.add(user.id);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || ref.read(asbOnboardingBusyProvider)) return;
        ref.read(asbOnboardingBusyProvider.notifier).state = true;
        unawaited(
          showFirstRunNameModal(
            context,
            ref,
            currentLocation: '/profile',
          ).whenComplete(() {
            if (mounted) {
              ref.read(asbOnboardingBusyProvider.notifier).state = false;
            }
          }),
        );
      });
    }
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
    final phone = user.phone?.trim() ?? '';
    final email = user.email?.trim() ?? '';
    final joinedJalali = PersianUtils.formatJalaliIso(user.createdAt);

    final defaultTxTab = orders.any((o) => o.groupKey == 'completed')
        ? 'completed'
        : orders.any((o) => o.groupKey == 'pending')
            ? 'pending'
            : orders.any((o) => o.groupKey == 'closed')
                ? 'closed'
                : 'completed';
    final effectiveTxTab = _txTab ?? defaultTxTab;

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
        controller: _scrollController,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.zero,
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(
              asbCenteredHorizontalPadding(
                MediaQuery.sizeOf(context).width,
                maxWidth: 900,
                minPadding: MediaQuery.sizeOf(context).width >= 768 ? 20 : 16,
              ),
              asbPageTopPadding(context, mobile: 16, desktop: 40),
              asbCenteredHorizontalPadding(
                MediaQuery.sizeOf(context).width,
                maxWidth: 900,
                minPadding: MediaQuery.sizeOf(context).width >= 768 ? 20 : 16,
              ),
              bottomInset,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // 1. `.account-hero` Card (`35-profile.css:18-506`)
                Container(
                  decoration: BoxDecoration(
                    color: palette.surface,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: palette.border),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x14000000),
                        blurRadius: 8,
                        offset: Offset(0, 2),
                      ),
                    ],
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // 2px fading ochre hairline
                      Opacity(
                        opacity: 0.8,
                        child: Container(
                          height: 2,
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [
                                AsbColors.ochre.withValues(alpha: 0.0),
                                AsbColors.ochre,
                                AsbColors.ochre,
                                AsbColors.ochre.withValues(alpha: 0.0),
                              ],
                              stops: const [0.0, 0.35, 0.65, 1.0],
                            ),
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(10, 10, 10, 0),
                        child: LayoutBuilder(
                          builder: (context, constraints) {
                            final shelfWidth = math.max(
                              180.0,
                              math.min(477.0, constraints.maxWidth - 12.0),
                            );
                            return Center(
                              child: SizedBox(
                                width: shelfWidth,
                                child: const _AccountHeroShelf(),
                              ),
                            );
                          },
                        ),
                      ),

                      // `.hero-id` block without avatar circle so the shelf stands unobstructed
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16.8, 12, 16.8, 0),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              displayName,
                              style: TextStyle(
                                fontFamily: AsbFonts.display,
                                fontSize: 20.48,
                                fontWeight: FontWeight.w700,
                                height: 1.45,
                                color: palette.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 4),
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
                          ],
                        ),
                      ),

                      Padding(
                        padding: const EdgeInsets.fromLTRB(16.8, 17.6, 16.8, 21.6),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            // Stats grid: 4-col row on desktop, 2x2 on mobile
                            LayoutBuilder(
                              builder: (context, statsConstraints) {
                                final statBoxes = <Widget>[
                                  _ProfileStatBox(
                                    svgIcon: AsbIcons.libTileBooks,
                                    value: PersianUtils.toPersianDigits(
                                      snapshot.ownedSlugs.length,
                                    ),
                                    label: 'کتاب‌های من',
                                    onTap: () => _openLibraryView(
                                      LibraryView.books,
                                      route: '/library?view=books',
                                    ),
                                  ),
                                  _ProfileStatBox(
                                    svgIcon: AsbIcons.notebook,
                                    value: PersianUtils.toPersianDigits(
                                      snapshot.totalMarksCount,
                                    ),
                                    label: 'یادداشت و برجسته‌ها',
                                    onTap: () => _openLibraryView(
                                      LibraryView.notebook,
                                      filter: NotebookFilter.all,
                                      route: '/library?view=notebook',
                                    ),
                                  ),
                                  _ProfileStatBox(
                                    svgIcon: AsbIcons.libTileGifts,
                                    value: PersianUtils.toPersianDigits(
                                      snapshot.totalGiftCount,
                                    ),
                                    label: 'هدیه‌ها',
                                    onTap: () => _openLibraryView(
                                      LibraryView.gifts,
                                      route: '/library?view=gifts',
                                    ),
                                  ),
                                  _ProfileStatBox(
                                    svgIcon: AsbIcons.commentBubble,
                                    value: PersianUtils.toPersianDigits(
                                      snapshot.myComments.length,
                                    ),
                                    label: 'دیدگاه‌ها',
                                    onTap: () => _openLibraryView(
                                      LibraryView.notebook,
                                      filter: NotebookFilter.comments,
                                      route: '/library?view=comments',
                                    ),
                                  ),
                                ];
                                if (statsConstraints.maxWidth >= 680) {
                                  return IntrinsicHeight(
                                    child: Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        for (var i = 0;
                                            i < statBoxes.length;
                                            i++) ...[
                                          if (i > 0) const SizedBox(width: 10),
                                          Expanded(child: statBoxes[i]),
                                        ],
                                      ],
                                    ),
                                  );
                                }
                                return Column(
                                  children: [
                                    IntrinsicHeight(
                                      child: Row(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.stretch,
                                        children: [
                                          Expanded(child: statBoxes[0]),
                                          const SizedBox(width: 8.8),
                                          Expanded(child: statBoxes[1]),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(height: 8.8),
                                    IntrinsicHeight(
                                      child: Row(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.stretch,
                                        children: [
                                          Expanded(child: statBoxes[2]),
                                          const SizedBox(width: 8.8),
                                          Expanded(child: statBoxes[3]),
                                        ],
                                      ),
                                    ),
                                  ],
                                );
                              },
                            ),
                            const SizedBox(height: 12),

                            // Compact Reading Lamp Card
                            _ProfileStreakLampCard(
                              narrative: computeStreakNarrative(
                                activityByDay: snapshot.activityCountByDay(),
                              ),
                              onTap: () => _openLibraryView(
                                LibraryView.stats,
                                route: '/library?view=stats',
                              ),
                            ),
                            const SizedBox(height: 12),

                            // Hero Actions Row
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
                                        horizontal: 8,
                                        vertical: 10.5,
                                      ),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                    ),
                                    child: const FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: Text(
                                        'اطلاعات حساب',
                                        maxLines: 1,
                                        style: TextStyle(
                                          fontFamily: AsbFonts.ui,
                                          fontSize: 13.2,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: OutlinedButton(
                                    onPressed: () => context.go('/library'),
                                    style: OutlinedButton.styleFrom(
                                      foregroundColor: AsbColors.ochre,
                                      side: const BorderSide(
                                        color: AsbColors.ochre,
                                      ),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 10.5,
                                      ),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                    ),
                                    child: const FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: Text(
                                        'مشاهده‌ی کتاب‌خانه',
                                        maxLines: 1,
                                        style: TextStyle(
                                          fontFamily: AsbFonts.ui,
                                          fontSize: 13.2,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Opacity(
                              opacity: 0.78,
                              child: SizedBox(
                                width: double.infinity,
                                child: OutlinedButton.icon(
                                  onPressed:
                                      auth.isLoading ? null : _confirmSignOut,
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: AsbColors.danger,
                                    side: const BorderSide(
                                      color: AsbColors.danger,
                                      width: 1,
                                    ),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 14,
                                      vertical: 8,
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
                                      fontSize: 12.8,
                                      fontWeight: FontWeight.w600,
                                    ),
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
                const SizedBox(height: 24),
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
                      svgIcon: AsbIcons.receipt,
                      title: 'تراکنش‌ها',
                      trailingChevronDown: _txExpanded,
                      onTap: () => setState(() => _txExpanded = !_txExpanded),
                    ),
                    if (_txExpanded)
                      _InlineTransactionsPanel(
                        orders: orders,
                        titleBySlug: titleBySlug,
                        activeTab: effectiveTxTab,
                        showAll: _txShowAll,
                        profileService: ref.read(profileServiceProvider),
                        onSelectTab: (tab) => setState(() => _txTab = tab),
                        onToggleShowAll: () =>
                            setState(() => _txShowAll = !_txShowAll),
                        onOrdersChanged: () {
                          ref.invalidate(profileOrdersProvider);
                          ref.invalidate(librarySnapshotProvider);
                        },
                      ),
                  ],
                ),

                // 3. Grouped Section: اعلان‌ها
                const SizedBox(height: 22.4),
                const _SectionCaption(title: 'اعلان‌ها'),
                const SizedBox(height: 8),
                _GroupedSettingsCard(
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 17.6,
                        vertical: 14.4,
                      ),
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
                              const SizedBox(width: 12.8),
                              Expanded(
                                child: Wrap(
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  spacing: 8,
                                  runSpacing: 4,
                                  children: [
                                    Text(
                                      'دریافت اعلان‌ها',
                                      style: TextStyle(
                                        fontFamily: AsbFonts.ui,
                                        fontSize: 14.72,
                                        color: palette.textPrimary,
                                      ),
                                    ),
                                    if (_notifPrefs.enabled)
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 9,
                                          vertical: 2.5,
                                        ),
                                        decoration: BoxDecoration(
                                          borderRadius:
                                              BorderRadius.circular(999),
                                          color: AsbColors.ochre
                                              .withValues(alpha: 0.10),
                                          border: Border.all(
                                            color: AsbColors.ochre
                                                .withValues(alpha: 0.28),
                                          ),
                                        ),
                                        child: const Text(
                                          'فعال',
                                          style: TextStyle(
                                            fontFamily: AsbFonts.ui,
                                            fontSize: 11,
                                            fontWeight: FontWeight.w500,
                                            color: AsbColors.ochre,
                                          ),
                                        ),
                                      )
                                    else
                                      SizedBox(
                                        width: double.infinity,
                                        child: Text(
                                          'غیرفعال است.',
                                          style: TextStyle(
                                            fontFamily: AsbFonts.ui,
                                            fontSize: 12.8,
                                            height: 1.6,
                                            color: palette.textSecondary,
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 12),
                              _AsbSwitch(
                                value: _notifPrefs.enabled,
                                onChanged: (next) {
                                  if (!_notifBusy) {
                                    _toggleMasterNotifications(next);
                                  }
                                },
                              ),
                            ],
                          ),
                          if (_notifPrefs.enabled) ...[
                            const SizedBox(height: 12),
                            Divider(height: 1, color: palette.border),
                            InkWell(
                              mouseCursor: SystemMouseCursors.click,
                              onTap: () => setState(
                                () => _notifTypesExpanded = !_notifTypesExpanded,
                              ),
                              child: SizedBox(
                                height: 50,
                                child: Row(
                                  children: [
                                    const AsbSvgIcon(
                                      AsbIcons.accountFilterLines,
                                      size: 20,
                                      color: AsbColors.ochre,
                                    ),
                                    const SizedBox(width: 12.8),
                                    Expanded(
                                      child: Text(
                                        'انتخاب نوع اعلان‌ها',
                                        style: TextStyle(
                                          fontFamily: AsbFonts.ui,
                                          fontSize: 14.4,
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
                                        fontSize: 12.8,
                                        color: palette.textSecondary,
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    AnimatedRotation(
                                      turns: _notifTypesExpanded ? -0.25 : 0.0,
                                      duration: const Duration(milliseconds: 180),
                                      child: AsbSvgIcon(
                                        AsbIcons.chevronLeft,
                                        size: 16,
                                        color: palette.textSecondary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            if (_notifTypesExpanded)
                              Container(
                                margin: const EdgeInsets.only(bottom: 4),
                                padding: const EdgeInsetsDirectional.fromSTEB(
                                  14.4,
                                  2,
                                  12,
                                  2,
                                ),
                                decoration: BoxDecoration(
                                  color: palette.body,
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Column(
                                  children: [
                                    _NotifKindToggle(
                                      label: 'آثار تازه',
                                      value: _notifPrefs.newWorks,
                                      onChanged: (v) =>
                                          _toggleChannelNotification('newWorks', v),
                                    ),
                                    Divider(height: 1, color: palette.border),
                                    _NotifKindToggle(
                                      label: 'دیدگاه‌های شما',
                                      value: _notifPrefs.comments,
                                      onChanged: (v) =>
                                          _toggleChannelNotification('comments', v),
                                    ),
                                    Divider(height: 1, color: palette.border),
                                    _NotifKindToggle(
                                      label: 'خبرهای نشر',
                                      value: _notifPrefs.news,
                                      onChanged: (v) =>
                                          _toggleChannelNotification('news', v),
                                    ),
                                    Divider(height: 1, color: palette.border),
                                    _NotifKindToggle(
                                      label: 'پیش‌خرید آثار',
                                      value: _notifPrefs.preorder,
                                      onChanged: (v) =>
                                          _toggleChannelNotification('preorder', v),
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        ],
                      ),
                    ),
                    Divider(height: 1, color: palette.border),
                    ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 56),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 17.6,
                          vertical: 12,
                        ),
                        child: Row(
                          children: [
                            const AsbSvgIcon(
                              AsbIcons.newsletterMail,
                              size: 20,
                              color: AsbColors.ochre,
                            ),
                            const SizedBox(width: 12.8),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'خبرنامه',
                                    style: TextStyle(
                                      fontFamily: AsbFonts.ui,
                                      fontSize: 14.72,
                                      color: palette.textPrimary,
                                    ),
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    email.isEmpty
                                        ? 'برای استفاده از خبرنامه لطفاً در قسمت اطلاعات حساب ایمیل خود را اضافه کنید.'
                                        : newsletterSubscribed
                                            ? 'شما عضو خبرنامه هستید.'
                                            : 'شما عضو خبرنامه نیستید.',
                                    style: TextStyle(
                                      fontFamily: AsbFonts.ui,
                                      fontSize: email.isEmpty ? 12.5 : 12.8,
                                      height: 1.6,
                                      fontWeight:
                                          (email.isNotEmpty &&
                                                  newsletterSubscribed)
                                              ? FontWeight.w500
                                              : FontWeight.w400,
                                      color: (email.isNotEmpty &&
                                              newsletterSubscribed)
                                          ? AsbColors.ochre
                                          : palette.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (email.isNotEmpty) ...[
                              const SizedBox(width: 10),
                              _AsbSwitch(
                                value: newsletterSubscribed,
                                enabled: !_togglingNewsletter,
                                onChanged: (next) async {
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
                                      setState(
                                        () => _optimisticNewsletter = updated,
                                      );
                                      ref.invalidate(
                                        profileNewsletterProvider,
                                      );
                                      showAsbToastWithMessenger(
                                        messenger,
                                        updated
                                            ? 'عضو خبرنامه شدید. سپاسگزاریم.'
                                            : 'عضویت شما لغو شد.',
                                      );
                                    }
                                  } catch (_) {
                                    if (mounted) {
                                      setState(
                                        () => _optimisticNewsletter = null,
                                      );
                                      showAsbToastWithMessenger(
                                        messenger,
                                        'انجام نشد. لطفاً دوباره تلاش کنید.',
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
                          ],
                        ),
                      ),
                    ),
                  ],
                ),

                // 4. Grouped Section: نشر اسب
                const SizedBox(height: 22.4),
                const _SectionCaption(title: 'نشر اسب'),
                const SizedBox(height: 8),
                _GroupedSettingsCard(
                  children: [
                    _SettingsRowTile(
                      svgIcon: AsbIcons.heart,
                      leadingIcon: const AsbSupportHeartIcon(
                        size: 20,
                        color: AsbColors.ochre,
                      ),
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
                    Divider(height: 1, color: palette.border),
                    _SettingsRowTile(
                      svgIcon: AsbIcons.flag,
                      title: 'پیشنهاد شما و گزارش مشکل',
                      onTap: () => showAsbFeedbackSheet(
                        context,
                        ref,
                        currentRoute: '/profile',
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 22),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 16,
                  ),
                  decoration: BoxDecoration(
                    color: palette.surface,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: palette.border),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'نشر اسب',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontFamily: AsbFonts.display,
                          fontSize: 15.5,
                          fontWeight: FontWeight.w600,
                          color: palette.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 2.5,
                        ),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(999),
                          color: AsbColors.ochre.withValues(alpha: 0.10),
                          border: Border.all(
                            color: AsbColors.ochre.withValues(alpha: 0.28),
                          ),
                        ),
                        child: Text(
                          'نسخه‌ی $kCurrentAppVersionLabel',
                          style: const TextStyle(
                            fontFamily: AsbFonts.ui,
                            fontSize: 11,
                            fontWeight: FontWeight.w500,
                            color: AsbColors.ochre,
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Container(
                        width: 56,
                        height: 1,
                        decoration: BoxDecoration(
                          color: AsbColors.ochre.withValues(alpha: 0.28),
                          borderRadius: BorderRadius.circular(1),
                        ),
                      ),
                      const SizedBox(height: 11),
                      Text(
                        'طراح و توسعه‌دهنده: امیرمحمد شیرازیان',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontFamily: AsbFonts.ui,
                          fontSize: 12,
                          color: palette.textSecondary,
                        ),
                      ),
                      Consumer(
                        builder: (context, ref, _) {
                          final update =
                              ref.watch(availableUpdateProvider).valueOrNull;
                          final downloadState =
                              ref.watch(asbUpdateDownloadProvider);
                          if (update == null || downloadState.isVisible) {
                            return const SizedBox.shrink();
                          }
                          return Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const SizedBox(height: 12),
                              OutlinedButton.icon(
                                key: const ValueKey<String>(
                                  'profile_about_update_btn',
                                ),
                                onPressed: () {
                                  ref
                                      .read(asbUpdateDownloadProvider.notifier)
                                      .startUpdate(update);
                                },
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: AsbColors.ochre,
                                  backgroundColor:
                                      AsbColors.ochre.withValues(alpha: 0.10),
                                  side: BorderSide(
                                    color:
                                        AsbColors.ochre.withValues(alpha: 0.34),
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 7,
                                  ),
                                  minimumSize: Size.zero,
                                  tapTargetSize:
                                      MaterialTapTargetSize.shrinkWrap,
                                ),
                                icon: const Icon(
                                  Icons.download_rounded,
                                  size: 15.5,
                                  color: AsbColors.ochre,
                                ),
                                label: const Text(
                                  'به‌روزرسانی به نسخه‌ی جدید',
                                  style: TextStyle(
                                    fontFamily: AsbFonts.ui,
                                    fontSize: 12.2,
                                    fontWeight: FontWeight.w600,
                                    color: AsbColors.ochre,
                                  ),
                                ),
                              ),
                            ],
                          );
                        },
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Compact 40x22 sliding switch mirroring website `.push-switch` (`35-profile.css:966-1007`).
class _AsbSwitch extends StatelessWidget {
  const _AsbSwitch({
    required this.value,
    required this.onChanged,
    this.enabled = true,
  });

  final bool value;
  final ValueChanged<bool> onChanged;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    final trackOff = Color.lerp(palette.textSecondary, palette.surface, 0.35)!;
    final trackOn = Color.lerp(AsbColors.ochre, palette.textPrimary, 0.28)!;
    final borderOff = palette.textSecondary.withValues(alpha: 0.75);

    return Semantics(
      toggled: value,
      enabled: enabled,
      child: Opacity(
        opacity: enabled ? 1.0 : 0.65,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: enabled ? () => onChanged(!value) : null,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOut,
            width: 40,
            height: 22,
            padding: const EdgeInsets.all(2),
            decoration: BoxDecoration(
              color: value ? trackOn : trackOff,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(
                color: value ? trackOn : borderOff,
                width: 1,
              ),
            ),
            child: AnimatedAlign(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOut,
              alignment: value ? Alignment.centerRight : Alignment.centerLeft,
              child: Container(
                width: 16,
                height: 16,
                decoration: BoxDecoration(
                  color: palette.surface,
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: borderOff,
                      spreadRadius: 1,
                    ),
                    const BoxShadow(
                      color: Color(0x14000000),
                      blurRadius: 4,
                      offset: Offset(0, 1),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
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
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontFamily: AsbFonts.ui,
                fontSize: 13.6,
                color: palette.textPrimary,
              ),
            ),
          ),
          _AsbSwitch(value: value, onChanged: onChanged),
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
    required this.profileService,
    required this.onSelectTab,
    required this.onToggleShowAll,
    required this.onOrdersChanged,
  });

  final List<UserOrderRecord> orders;
  final Map<String, String> titleBySlug;
  final String activeTab;
  final bool showAll;
  final ProfileService profileService;
  final ValueChanged<String> onSelectTab;
  final VoidCallback onToggleShowAll;
  final VoidCallback onOrdersChanged;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final goodColor =
        isDark ? const Color(0xFF81C784) : const Color(0xFF286E2C);
    final ochreColor = isDark
        ? AsbColors.ochre
        : Color.lerp(AsbColors.ochre, palette.textPrimary, 0.45)!;
    final dangerColor = isDark
        ? const Color(0xFFE57373)
        : Color.lerp(AsbColors.danger, palette.textPrimary, 0.30)!;
    final foldFg = isDark ? AsbColors.foldDark : AsbColors.foldLight;

    final groups = [
      (
        key: 'completed',
        label: 'پرداخت موفق',
        tint: goodColor,
        items: orders.where((o) => o.groupKey == 'completed').toList(),
      ),
      (
        key: 'pending',
        label: 'در انتظار',
        tint: ochreColor,
        items: orders.where((o) => o.groupKey == 'pending').toList(),
      ),
      (
        key: 'closed',
        label: 'ناموفق',
        tint: dangerColor,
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
        border: Border(top: BorderSide(color: palette.border)),
      ),
      padding: const EdgeInsets.all(10),
      child: Container(
        decoration: BoxDecoration(
          color: palette.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: palette.border),
          boxShadow: const [
            BoxShadow(
              color: Color(0x14000000),
              blurRadius: 8,
              offset: Offset(0, 2),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Equal 3-column `.tx-tabs` grid (`35-profile.css:1455-1542`)
            Padding(
              padding: const EdgeInsets.fromLTRB(10.4, 13.6, 10.4, 12),
              child: IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var i = 0; i < groups.length; i++) ...[
                      if (i > 0) const SizedBox(width: 7.2),
                      Expanded(
                        child: _TxFilterTabCard(
                          label: groups[i].label,
                          count: groups[i].items.length,
                          tint: groups[i].tint,
                          selected: groups[i].key == activeTab,
                          onTap: () => onSelectTab(groups[i].key),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            if (orders.isEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
                child: Text(
                  'هنوز تراکنشی ندارید.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: AsbFonts.ui,
                    fontSize: 13,
                    color: palette.textSecondary,
                  ),
                ),
              )
            else if (shown.isEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
                child: Text(
                  'تراکنشی در این دسته نیست.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: AsbFonts.ui,
                    fontSize: 13,
                    color: palette.textSecondary,
                  ),
                ),
              )
            else ...[
              for (var i = 0; i < shown.length; i++) ...[
                if (i > 0)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 18.4),
                    child: _DashedLineDivider(color: palette.border),
                  ),
                _TransactionItemCard(
                  order: shown[i],
                  titleBySlug: titleBySlug,
                  profileService: profileService,
                  goodColor: goodColor,
                  ochreColor: ochreColor,
                  dangerColor: dangerColor,
                  onChanged: onOrdersChanged,
                ),
              ],
              if (current.items.length > 3)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 6.4, 16, 14.4),
                  child: Center(
                    child: OutlinedButton(
                      onPressed: onToggleShowAll,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: foldFg,
                        backgroundColor: Colors.transparent,
                        minimumSize: const Size(0, 44),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 19.2,
                          vertical: 8,
                        ),
                        side: BorderSide(
                          color: AsbColors.ochre.withValues(alpha: 0.28),
                        ),
                        shape: const StadiumBorder(),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Flexible(
                            child: Text(
                              showAll ? 'بستن' : 'نمایش همه‌ی تراکنش‌ها',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontFamily: AsbFonts.ui,
                                fontSize: 13.6,
                                fontWeight: FontWeight.w600,
                                color: foldFg,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6.4),
                          AnimatedRotation(
                            turns: showAll ? 0.5 : 0.0,
                            duration: const Duration(milliseconds: 180),
                            child: AsbSvgIcon(
                              AsbIcons.chevronDown,
                              size: 15,
                              color: foldFg,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                )
              else
                const SizedBox(height: 6),
            ],
          ],
        ),
      ),
    );
  }
}

class _TxFilterTabCard extends StatelessWidget {
  const _TxFilterTabCard({
    required this.label,
    required this.count,
    required this.tint,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final int count;
  final Color tint;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    final activeBorder = Color.lerp(palette.border, tint, 0.70)!;
    return Material(
      color: selected ? tint.withValues(alpha: 0.07) : Colors.transparent,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        mouseCursor: SystemMouseCursors.click,
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.fromLTRB(4, 8.5, 4, 9),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: selected ? activeBorder : palette.textSecondary.withValues(alpha: 0.75),
              width: selected ? 1.5 : 1.0,
            ),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  PersianUtils.toPersianDigits(count),
                  maxLines: 1,
                  style: TextStyle(
                    fontFamily: AsbFonts.ui,
                    fontSize: 17.5,
                    fontWeight: FontWeight.w700,
                    fontFeatures: const [FontFeature.tabularFigures()],
                    height: 1.35,
                    color: tint,
                  ),
                ),
              ),
              const SizedBox(height: 2.4),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  label,
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  softWrap: false,
                  style: TextStyle(
                    fontFamily: AsbFonts.ui,
                    fontSize: 11.5,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                    height: 1.5,
                    color: selected ? palette.textPrimary : palette.textSecondary,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TransactionItemCard extends StatefulWidget {
  const _TransactionItemCard({
    required this.order,
    required this.titleBySlug,
    required this.profileService,
    required this.goodColor,
    required this.ochreColor,
    required this.dangerColor,
    required this.onChanged,
  });

  final UserOrderRecord order;
  final Map<String, String> titleBySlug;
  final ProfileService profileService;
  final Color goodColor;
  final Color ochreColor;
  final Color dangerColor;
  final VoidCallback onChanged;

  @override
  State<_TransactionItemCard> createState() => _TransactionItemCardState();
}

class _TransactionItemCardState extends State<_TransactionItemCard> {
  static const _billingTelegramUrl = 'https://t.me/asb_pub_billing';

  bool _verifying = false;
  bool _canceling = false;
  String? _verifyText;
  String? _cancelText;
  Timer? _resetTimer;

  @override
  void dispose() {
    _resetTimer?.cancel();
    super.dispose();
  }

  Future<void> _verifyOrder() async {
    if (_verifying || _canceling) return;
    setState(() {
      _verifying = true;
      _verifyText = 'در حال بررسی…';
    });
    final messenger = ScaffoldMessenger.of(context);
    var ok = false;
    try {
      ok = await widget.profileService.verifyPendingOrder(
        widget.order.orderCode,
      );
    } catch (_) {
      ok = false;
    }
    if (!mounted) return;
    if (ok) {
      setState(() => _verifyText = 'تأیید شد');
      showAsbToastWithMessenger(messenger, 'پرداخت تأیید شد.');
      widget.onChanged();
      return;
    }
    setState(() => _verifyText = 'هنوز تأیید نشده‌است');
    _resetTimer?.cancel();
    _resetTimer = Timer(const Duration(milliseconds: 2600), () {
      if (mounted) {
        setState(() {
          _verifying = false;
          _verifyText = null;
        });
      }
    });
  }

  Future<void> _cancelOrder() async {
    if (_verifying || _canceling) return;
    setState(() {
      _canceling = true;
      _cancelText = 'در حال لغو…';
    });
    final messenger = ScaffoldMessenger.of(context);
    var ok = false;
    try {
      ok = await widget.profileService.cancelPendingOrder(
        widget.order.orderCode,
      );
    } catch (_) {
      ok = false;
    }
    if (!mounted) return;
    if (ok) {
      setState(() => _cancelText = 'لغو شد');
      showAsbToastWithMessenger(messenger, 'سفارش لغو شد.');
      widget.onChanged();
      return;
    }
    setState(() => _cancelText = 'خطا در لغو سفارش');
    _resetTimer?.cancel();
    _resetTimer = Timer(const Duration(milliseconds: 2400), () {
      if (mounted) {
        setState(() {
          _canceling = false;
          _cancelText = null;
        });
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    final order = widget.order;
    final titles = [
      for (final s in order.slugs) widget.titleBySlug[s] ?? s,
    ].join('، ');
    final workTitle = titles.isNotEmpty ? titles : 'خرید';
    final pDate = PersianUtils.formatJalaliSlashIso(order.createdAt);

    final statusColor = switch (order.groupKey) {
      'completed' => widget.goodColor,
      'closed' => widget.dangerColor,
      _ => widget.ochreColor,
    };
    final statusFillAlpha = order.groupKey == 'closed' ? 0.06 : 0.07;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 18.4, vertical: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Line 1: Work Title (t) + Verdict Pill (s)
          Row(
            children: [
              Expanded(
                child: Text(
                  workTitle,
                  style: TextStyle(
                    fontFamily: AsbFonts.primary,
                    fontSize: 15.04,
                    fontWeight: FontWeight.w700,
                    height: 1.75,
                    color: palette.textPrimary,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: statusFillAlpha),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: statusColor.withValues(alpha: 0.45),
                  ),
                ),
                child: Text(
                  order.statusLabel,
                  style: TextStyle(
                    fontFamily: AsbFonts.ui,
                    fontSize: 11.84,
                    fontWeight: FontWeight.w600,
                    height: 1.5,
                    color: statusColor,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6.4),

          // Line 2: Amount (m-start) + Jalali Slash Date (m-end)
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Text(
                  PersianUtils.formatTomanExact(order.totalAmount),
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: AsbFonts.ui,
                    fontSize: 13.76,
                    fontWeight: FontWeight.w600,
                    color: widget.ochreColor,
                  ),
                ),
              ),
              if (pDate.isNotEmpty) ...[
                const SizedBox(width: 8),
                Text(
                  pDate,
                  style: TextStyle(
                    fontFamily: AsbFonts.ui,
                    fontSize: 12,
                    color: palette.textSecondary,
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 6.4),

          // Line 3: Full-width dashed LTR tracking code copy chip (`.tx-code-copy`)
          Material(
            color: Colors.transparent,
            borderRadius: BorderRadius.circular(8),
            child: InkWell(
              mouseCursor: SystemMouseCursors.click,
              borderRadius: BorderRadius.circular(8),
              onTap: () async {
                final messenger = ScaffoldMessenger.of(context);
                try {
                  await Clipboard.setData(ClipboardData(text: order.orderCode));
                  showAsbToastWithMessenger(messenger, 'کد پیگیری کپی شد.');
                } catch (_) {
                  showAsbToastWithMessenger(messenger, 'کد پیگیری کپی نشد.');
                }
              },
              child: CustomPaint(
                painter: _DashedRoundedRectPainter(
                  color: palette.textSecondary.withValues(alpha: 0.75),
                  radius: 8,
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10.4,
                    vertical: 4.8,
                  ),
                  child: Directionality(
                    textDirection: TextDirection.ltr,
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            order.orderCode,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 12,
                              height: 1.8,
                              color: palette.textSecondary,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        AsbSvgIcon(
                          AsbIcons.copy,
                          size: 14,
                          color: palette.textSecondary.withValues(alpha: 0.85),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),

          // Expired order help note (matching `profile_template.html:2020-2025`)
          if (order.status.toLowerCase() == 'expired') ...[
            const SizedBox(height: 9.6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14.4, vertical: 9.6),
              decoration: BoxDecoration(
                color: widget.ochreColor.withValues(alpha: 0.07),
                borderRadius: BorderRadius.circular(8),
                border: BorderDirectional(
                  start: BorderSide(color: widget.ochreColor, width: 3),
                ),
              ),
              child: Text.rich(
                TextSpan(
                  style: TextStyle(
                    fontFamily: AsbFonts.primary,
                    fontSize: 13.12,
                    height: 1.9,
                    color: palette.textSecondary,
                  ),
                  children: [
                    const TextSpan(
                      text:
                          'چنان‌چه هزینه را پرداخت کرده‌اید، لطفاً شناسه‌ی پیگیری را برای فعال‌سازی اثر به ',
                    ),
                    TextSpan(
                      text: 'پشتیبانی نشر اسب',
                      style: TextStyle(
                        color: widget.ochreColor,
                        fontWeight: FontWeight.w600,
                        decoration: TextDecoration.underline,
                        decorationColor: widget.ochreColor,
                      ),
                      recognizer: TapGestureRecognizer()
                        ..onTap = () => launchUrl(
                              Uri.parse(_billingTelegramUrl),
                              mode: LaunchMode.externalApplication,
                            ),
                    ),
                    const TextSpan(text: ' در تلگرام بفرستید.'),
                  ],
                ),
              ),
            ),
          ],

          // Pending order actions (`بررسی پرداخت` & `لغو سفارش`)
          if (order.groupKey == 'pending') ...[
            const SizedBox(height: 9.6),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton(
                  onPressed: _verifying || _canceling ? null : _verifyOrder,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: widget.ochreColor,
                    side: BorderSide(color: widget.ochreColor),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                  child: Text(
                    _verifyText ?? 'بررسی پرداخت',
                    style: const TextStyle(
                      fontFamily: AsbFonts.ui,
                      fontSize: 12.8,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                OutlinedButton(
                  onPressed: _verifying || _canceling ? null : _cancelOrder,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: widget.dangerColor,
                    side: BorderSide(
                      color: widget.dangerColor.withValues(alpha: 0.6),
                    ),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                  child: Text(
                    _cancelText ?? 'لغو سفارش',
                    style: const TextStyle(
                      fontFamily: AsbFonts.ui,
                      fontSize: 12.8,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _DashedRoundedRectPainter extends CustomPainter {
  const _DashedRoundedRectPainter({
    required this.color,
    required this.radius,
  });

  final Color color;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;
    final path = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(0.5, 0.5, size.width - 1, size.height - 1),
          Radius.circular(radius),
        ),
      );
    const dash = 4.0;
    const gap = 3.0;
    for (final metric in path.computeMetrics()) {
      var dist = 0.0;
      while (dist < metric.length) {
        final next = math.min(dist + dash, metric.length);
        canvas.drawPath(metric.extractPath(dist, next), paint);
        dist += dash + gap;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DashedRoundedRectPainter old) =>
      old.color != color || old.radius != radius;
}

class _DashedLineDivider extends StatelessWidget {
  const _DashedLineDivider({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 1,
      child: CustomPaint(painter: _DashedLinePainter(color: color)),
    );
  }
}

class _DashedLinePainter extends CustomPainter {
  const _DashedLinePainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.0;
    var x = 0.0;
    const dash = 4.0;
    const gap = 3.0;
    while (x < size.width) {
      canvas.drawLine(
        Offset(x, 0.5),
        Offset(math.min(x + dash, size.width), 0.5),
        paint,
      );
      x += dash + gap;
    }
  }

  @override
  bool shouldRepaint(covariant _DashedLinePainter old) => old.color != color;
}

/// Full 1:1 `اطلاعات حساب` bottom sheet matching `step_111_shot_1_account_info_expanded.png`
/// and `profile_template.html:513-644`.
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
  String? _nameMsg;
  bool _nameMsgErr = false;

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
    final user = widget.profileService.supabase?.auth.currentUser;
    final currentEmail = user?.email?.trim() ?? '';
    final currentPhone = user?.phone?.trim() ?? '';
    if (currentEmail.isNotEmpty) {
      _emailCtrl.text = currentEmail;
    } else {
      _editingEmail = true;
    }
    if (currentPhone.isNotEmpty) {
      _phoneCtrl.text =
          PersianUtils.toPersianDigits(PersianUtils.toLocalIranPhone(currentPhone));
    } else {
      _editingPhone = true;
    }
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
    if (name.isEmpty || _savingName) {
      if (name.isEmpty) {
        setState(() {
          _nameMsg = 'لطفاً نام خود را بنویسید.';
          _nameMsgErr = true;
        });
      }
      return;
    }
    setState(() {
      _savingName = true;
      _nameMsg = null;
      _nameMsgErr = false;
    });
    try {
      await widget.profileService.updateDisplayName(name);
      widget.onUpdated();
      if (mounted) {
        setState(() {
          _nameMsg = 'نام شما ذخیره شد.';
          _nameMsgErr = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _nameMsg = 'ذخیره‌ی نام انجام نشد.';
          _nameMsgErr = true;
        });
      }
    } finally {
      if (mounted) setState(() => _savingName = false);
    }
  }

  Future<void> _openDeleteDialog() async {
    final result = await showDialog<String>(
      context: context,
      useRootNavigator: true,
      builder: (_) => const _DeleteAccountConfirmDialog(),
    );
    if (!mounted) return;
    if (result == 'privacy') {
      Navigator.of(context).pop();
      context.push('/privacy');
      return;
    }
    if (result != 'confirm') return;
    try {
      await widget.profileService.deleteOwnAccount();
      if (!mounted) return;
      widget.onAccountDeleted();
      Navigator.of(context).pop();
    } catch (_) {
      if (mounted) {
        showAsbToast(
          context,
          'حذف حساب انجام نشد. لطفاً دوباره تلاش کنید یا با ما تماس بگیرید.',
        );
      }
    }
  }

  InputDecoration _fieldDecoration(
    AsbPalette palette, {
    String? hintText,
  }) {
    return InputDecoration(
      hintText: hintText,
      hintStyle: TextStyle(
        fontFamily: AsbFonts.primary,
        fontSize: 13.5,
        color: palette.textSecondary.withValues(alpha: 0.7),
      ),
      filled: true,
      fillColor: palette.body,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: BorderSide(color: palette.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: BorderSide(color: palette.border),
      ),
      disabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: BorderSide(color: palette.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: AsbColors.ochre),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    final user = widget.profileService.supabase?.auth.currentUser;
    final hasEmail = (user?.email?.trim() ?? '').isNotEmpty;
    final hasPhone = (user?.phone?.trim() ?? '').isNotEmpty;
    final labelStyle = TextStyle(
      fontFamily: AsbFonts.ui,
      fontSize: 14.4,
      fontWeight: FontWeight.w700,
      color: palette.textPrimary,
    );

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Container(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height - 12,
        ),
        decoration: BoxDecoration(
          color: palette.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        ),
        padding: EdgeInsets.fromLTRB(
          14,
          12,
          14,
          MediaQuery.viewInsetsOf(context).bottom +
              MediaQuery.viewPaddingOf(context).bottom +
              12,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Centered 40x4 drag handle pill
            Center(
              child: Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(top: 2, bottom: 10),
                decoration: BoxDecoration(
                  color: palette.border,
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
            ),

            // Fixed header with top-left `×` and centered `اطلاعات حساب`
            Stack(
              alignment: Alignment.center,
              children: [
                Text(
                  'اطلاعات حساب',
                  style: TextStyle(
                    fontFamily: AsbFonts.display,
                    fontSize: 19.2,
                    fontWeight: FontWeight.w700,
                    color: palette.textPrimary,
                  ),
                ),
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: Tooltip(
                    message: 'بستن',
                    child: InkWell(
                      mouseCursor: SystemMouseCursors.click,
                      onTap: () => Navigator.of(context).pop(),
                      borderRadius: BorderRadius.circular(10),
                      child: SizedBox(
                        width: 34,
                        height: 34,
                        child: Center(
                          child: AsbSvgIcon(
                            AsbIcons.close,
                            size: 20,
                            color: palette.textSecondary,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),

            // Scrollable modal body matching `#edit-profile-modal .auth-modal-body`
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsetsDirectional.only(end: 6),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text('نام و نام خانوادگی', style: labelStyle),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _nameCtrl,
                      contextMenuBuilder: buildAsbTextContextMenu,
                      style: TextStyle(
                        fontFamily: AsbFonts.primary,
                        fontSize: 15,
                        color: palette.textPrimary,
                      ),
                      decoration: _fieldDecoration(
                        palette,
                        hintText: 'نام و نام خانوادگی خود را بنویسید.',
                      ),
                    ),
                    const SizedBox(height: 14),
                    FilledButton(
                      onPressed: _savingName ? null : _saveName,
                      style: FilledButton.styleFrom(
                        backgroundColor: AsbColors.ochre,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 13.6),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                      child: Text(
                        _savingName ? 'در حال ذخیره…' : 'ذخیره',
                        style: const TextStyle(
                          fontFamily: AsbFonts.ui,
                          fontSize: 15.2,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    if (_nameMsg != null) ...[
                      const SizedBox(height: 8),
                      Text(
                        _nameMsg!,
                        style: TextStyle(
                          fontFamily: AsbFonts.ui,
                          fontSize: 12.5,
                          color: _nameMsgErr
                              ? AsbColors.danger
                              : palette.badgeFree,
                        ),
                      ),
                    ],
                    const SizedBox(height: 20),

                    // Email block with `.profile-field-head` & 40x40 edit pencil button
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('نشانی ایمیل', style: labelStyle),
                        if (hasEmail && !_awaitingEmailOtp)
                          InkWell(
                            mouseCursor: SystemMouseCursors.click,
                            onTap: () => setState(() {
                              _editingEmail = !_editingEmail;
                              _emailMsg = null;
                            }),
                            borderRadius: BorderRadius.circular(10),
                            child: SizedBox(
                              width: 40,
                              height: 40,
                              child: Center(
                                child: AsbSvgIcon(
                                  AsbIcons.pencil,
                                  size: 18,
                                  color: _editingEmail
                                      ? AsbColors.ochre
                                      : palette.textSecondary,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    if (!_awaitingEmailOtp) ...[
                      TextField(
                        controller: _emailCtrl,
                        contextMenuBuilder: buildAsbTextContextMenu,
                        enabled: _editingEmail || !hasEmail,
                        keyboardType: TextInputType.emailAddress,
                        textDirection: TextDirection.ltr,
                        textAlign: TextAlign.left,
                        style: TextStyle(
                          fontFamily: AsbFonts.ui,
                          fontSize: 14.5,
                          color: palette.textPrimary,
                        ),
                        decoration: _fieldDecoration(
                          palette,
                          hintText: 'نشانی ایمیل خود را بنویسید.',
                        ),
                      ),
                      if (_editingEmail || !hasEmail) ...[
                        const SizedBox(height: 12),
                        FilledButton(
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
                                        _emailMsg = null;
                                      } else {
                                        _emailMsg = err;
                                      }
                                    });
                                  }
                                },
                          style: FilledButton.styleFrom(
                            backgroundColor: AsbColors.ochre,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 13.6),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                          child: Text(
                            _emailBusy ? 'در حال ارسال…' : 'ارسال کد تأیید',
                            style: const TextStyle(
                              fontFamily: AsbFonts.ui,
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ] else ...[
                      Text(
                        'کد شش‌رقمی به نشانی ایمیل شما ارسال شد.',
                        style: TextStyle(
                          fontFamily: AsbFonts.ui,
                          fontSize: 13,
                          color: palette.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: _emailOtpCtrl,
                        contextMenuBuilder: buildAsbTextContextMenu,
                        keyboardType: TextInputType.number,
                        textDirection: TextDirection.ltr,
                        decoration: _fieldDecoration(
                          palette,
                          hintText: 'کد تأیید',
                        ),
                      ),
                      const SizedBox(height: 10),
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
                                      _emailMsg = 'ایمیل با موفقیت متصل شد.';
                                      widget.onUpdated();
                                    } else {
                                      _emailMsg = err;
                                    }
                                  });
                                }
                              },
                        style: FilledButton.styleFrom(
                          backgroundColor: AsbColors.ochre,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 13),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                        child: const Text('تأیید و اتصال ایمیل'),
                      ),
                      const SizedBox(height: 8),
                      OutlinedButton(
                        onPressed: () => setState(() {
                          _awaitingEmailOtp = false;
                          _editingEmail = true;
                        }),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AsbColors.ochre,
                          side: const BorderSide(color: AsbColors.ochre),
                          padding: const EdgeInsets.symmetric(vertical: 11),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                        child: const Text('اصلاح ایمیل'),
                      ),
                    ],
                    if (_emailMsg != null) ...[
                      const SizedBox(height: 8),
                      Text(
                        _emailMsg!,
                        style: TextStyle(
                          fontFamily: AsbFonts.ui,
                          fontSize: 12.5,
                          color: palette.textSecondary,
                        ),
                      ),
                    ],
                    const SizedBox(height: 20),

                    // Phone block with `.profile-field-head` & 40x40 edit pencil button
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('شماره‌ی همراه', style: labelStyle),
                        if (hasPhone && !_awaitingPhoneOtp)
                          InkWell(
                            mouseCursor: SystemMouseCursors.click,
                            onTap: () => setState(() {
                              _editingPhone = !_editingPhone;
                              _phoneMsg = null;
                            }),
                            borderRadius: BorderRadius.circular(10),
                            child: SizedBox(
                              width: 40,
                              height: 40,
                              child: Center(
                                child: AsbSvgIcon(
                                  AsbIcons.pencil,
                                  size: 18,
                                  color: _editingPhone
                                      ? AsbColors.ochre
                                      : palette.textSecondary,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    if (!_awaitingPhoneOtp) ...[
                      TextField(
                        controller: _phoneCtrl,
                        contextMenuBuilder: buildAsbTextContextMenu,
                        enabled: _editingPhone || !hasPhone,
                        keyboardType: TextInputType.phone,
                        inputFormatters: const [PersianDigitsInputFormatter()],
                        textDirection: TextDirection.ltr,
                        textAlign: TextAlign.left,
                        style: TextStyle(
                          fontFamily: AsbFonts.ui,
                          fontSize: 14.5,
                          color: palette.textPrimary,
                        ),
                        decoration: _fieldDecoration(
                          palette,
                          hintText: 'شماره‌ی همراه خود را بنویسید.',
                        ),
                      ),
                      if (_editingPhone || !hasPhone) ...[
                        const SizedBox(height: 12),
                        FilledButton(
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
                                        _phoneMsg = null;
                                      } else {
                                        _phoneMsg = res.error;
                                      }
                                    });
                                  }
                                },
                          style: FilledButton.styleFrom(
                            backgroundColor: AsbColors.ochre,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 13.6),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                          child: Text(
                            _phoneBusy ? 'در حال ارسال…' : 'ارسال کد تأیید',
                            style: const TextStyle(
                              fontFamily: AsbFonts.ui,
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ] else ...[
                      Text(
                        'کد شش‌رقمی به شماره‌ی همراه شما ارسال شد.',
                        style: TextStyle(
                          fontFamily: AsbFonts.ui,
                          fontSize: 13,
                          color: palette.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: _phoneOtpCtrl,
                        contextMenuBuilder: buildAsbTextContextMenu,
                        keyboardType: TextInputType.number,
                        inputFormatters: const [PersianDigitsInputFormatter()],
                        textDirection: TextDirection.ltr,
                        decoration: _fieldDecoration(
                          palette,
                          hintText: 'کد تأیید',
                        ),
                      ),
                      const SizedBox(height: 10),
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
                        style: FilledButton.styleFrom(
                          backgroundColor: AsbColors.ochre,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 13),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                        child: const Text('تأیید شماره'),
                      ),
                    ],
                    if (_phoneMsg != null) ...[
                      const SizedBox(height: 8),
                      Text(
                        _phoneMsg!,
                        style: TextStyle(
                          fontFamily: AsbFonts.ui,
                          fontSize: 12.5,
                          color: palette.textSecondary,
                        ),
                      ),
                    ],

                    // Bottom danger delete door (`profile_template.html:609-617`, `35-profile.css:1963-1998`)
                    const SizedBox(height: 24),
                    Container(
                      padding: const EdgeInsets.only(top: 17.6),
                      decoration: BoxDecoration(
                        border: Border(top: BorderSide(color: palette.border)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text.rich(
                            TextSpan(
                              style: TextStyle(
                                fontFamily: AsbFonts.ui,
                                fontSize: 12.8,
                                height: 1.9,
                                color: palette.textSecondary,
                              ),
                              children: [
                                const TextSpan(
                                  text:
                                      'با حذف حساب، اطلاعات و کتاب‌خانه‌ی شما برای همیشه پاک می‌شوند و دسترسی به آثار خریداری‌شده از بین می‌رود. جزئیات بیش‌تر را در ',
                                ),
                                TextSpan(
                                  text: 'صفحه‌ی حریم خصوصی',
                                  style: const TextStyle(
                                    color: AsbColors.ochre,
                                    fontWeight: FontWeight.w600,
                                    decoration: TextDecoration.underline,
                                    decorationColor: AsbColors.ochre,
                                  ),
                                  recognizer: TapGestureRecognizer()
                                    ..onTap = () {
                                      Navigator.of(context).pop();
                                      context.push('/privacy');
                                    },
                                ),
                                const TextSpan(text: ' بخوانید.'),
                              ],
                            ),
                          ),
                          const SizedBox(height: 12),
                          OutlinedButton(
                            onPressed: _openDeleteDialog,
                            style: OutlinedButton.styleFrom(
                              foregroundColor: AsbColors.danger,
                              side: BorderSide(
                                color: AsbColors.danger.withValues(alpha: 0.55),
                              ),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 13.6,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            child: const Text(
                              'حذف حساب کاربری',
                              style: TextStyle(
                                fontFamily: AsbFonts.ui,
                                fontSize: 12.8,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Line-art bookshelf + potted plants SVG with live Persian digital clock
/// (`profile_template.html:80-255`, `35-profile.css:69-140`).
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

    final hh = PersianUtils.toPersianDigits(_now.hour.toString().padLeft(2, '0'));
    final mm = PersianUtils.toPersianDigits(_now.minute.toString().padLeft(2, '0'));
    final colonOpacity = _now.second % 2 == 1 ? 0.25 : 1.0;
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
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            hh,
                            style: const TextStyle(
                              fontFamily: AsbFonts.ui,
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: glowColor,
                              letterSpacing: 1.0,
                            ),
                          ),
                          AnimatedOpacity(
                            opacity: colonOpacity,
                            duration: const Duration(milliseconds: 120),
                            child: const Padding(
                              padding: EdgeInsets.symmetric(horizontal: 1),
                              child: Text(
                                ':',
                                style: TextStyle(
                                  fontFamily: AsbFonts.ui,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: glowColor,
                                ),
                              ),
                            ),
                          ),
                          Text(
                            mm,
                            style: const TextStyle(
                              fontFamily: AsbFonts.ui,
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: glowColor,
                              letterSpacing: 1.0,
                            ),
                          ),
                        ],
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
      padding: const EdgeInsets.only(bottom: 2.4),
      child: Row(
        children: [
          Opacity(
            opacity: 0.85,
            child: AsbSvgIcon(svgIcon, size: 15, color: AsbColors.ochre),
          ),
          const SizedBox(width: 6.4),
          Expanded(
            child: Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textDirection: ltr ? TextDirection.ltr : null,
              textAlign: ltr ? TextAlign.right : null,
              style: TextStyle(
                fontFamily: AsbFonts.ui,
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
      color: AsbColors.ochre.withValues(alpha: 0.045),
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        mouseCursor: SystemMouseCursors.click,
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          padding: const EdgeInsets.fromLTRB(6.4, 10.4, 6.4, 9.6),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: palette.border),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Opacity(
                opacity: 0.8,
                child: AsbSvgIcon(svgIcon, size: 20, color: AsbColors.ochre),
              ),
              const SizedBox(height: 1.6),
              Text(
                value,
                style: TextStyle(
                  fontFamily: AsbFonts.display,
                  fontSize: 21.6,
                  fontWeight: FontWeight.w700,
                  height: 1.5,
                  color: palette.textPrimary,
                ),
              ),
              const SizedBox(height: 1.6),
              Text(
                label,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: AsbFonts.ui,
                  fontSize: 11.6,
                  height: 1.4,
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
      padding: const EdgeInsetsDirectional.only(start: 5.6),
      child: Text(
        title,
        style: TextStyle(
          fontFamily: AsbFonts.ui,
          fontSize: 12.8,
          fontWeight: FontWeight.w600,
          color: palette.textSecondary,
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
    this.leadingIcon,
    this.trailingChevronDown,
  });

  final String svgIcon;
  final String title;
  final VoidCallback onTap;
  final Widget? leadingIcon;
  final bool? trailingChevronDown;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    return InkWell(
      mouseCursor: SystemMouseCursors.click,
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 56),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 17.6, vertical: 12),
          child: Row(
            children: [
              leadingIcon ?? AsbSvgIcon(svgIcon, size: 20, color: AsbColors.ochre),
              const SizedBox(width: 12.8),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    fontFamily: AsbFonts.ui,
                    fontSize: 14.72,
                    color: palette.textPrimary,
                  ),
                ),
              ),
              AnimatedRotation(
                turns: trailingChevronDown == true ? -0.25 : 0.0,
                duration: const Duration(milliseconds: 180),
                child: AsbSvgIcon(
                  AsbIcons.chevronLeft,
                  size: 16,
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

class _DeleteAccountConfirmDialog extends StatefulWidget {
  const _DeleteAccountConfirmDialog();

  @override
  State<_DeleteAccountConfirmDialog> createState() =>
      _DeleteAccountConfirmDialogState();
}

class _DeleteAccountConfirmDialogState
    extends State<_DeleteAccountConfirmDialog> {
  final _confirmCtrl = TextEditingController();

  @override
  void dispose() {
    _confirmCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Dialog(
        backgroundColor: palette.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: palette.border),
        ),
        insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: Tooltip(
                  message: 'بستن',
                  child: InkWell(
                    mouseCursor: SystemMouseCursors.click,
                    onTap: () => Navigator.of(context).pop(),
                    borderRadius: BorderRadius.circular(10),
                    child: SizedBox(
                      width: 34,
                      height: 34,
                      child: Center(
                        child: AsbSvgIcon(
                          AsbIcons.close,
                          size: 20,
                          color: palette.textSecondary,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              Text(
                'حذف حساب',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: AsbFonts.display,
                  fontSize: 19,
                  fontWeight: FontWeight.w700,
                  color: palette.textPrimary,
                ),
              ),
              const SizedBox(height: 12),
              Text.rich(
                TextSpan(
                  style: TextStyle(
                    fontFamily: AsbFonts.primary,
                    fontSize: 14,
                    height: 1.85,
                    color: palette.textSecondary,
                  ),
                  children: [
                    const TextSpan(text: 'برای اطمینان، واژه‌ی '),
                    TextSpan(
                      text: 'حذف',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: palette.textPrimary,
                      ),
                    ),
                    const TextSpan(
                      text:
                          ' را در کادر زیر بنویسید. پس از تأیید، امکان بازیابی حساب وجود ندارد. لطفاً پیش از تأیید، ',
                    ),
                    TextSpan(
                      text: 'صفحه‌ی حریم خصوصی',
                      style: const TextStyle(
                        color: AsbColors.ochre,
                        fontWeight: FontWeight.w600,
                        decoration: TextDecoration.underline,
                        decorationColor: AsbColors.ochre,
                      ),
                      recognizer: TapGestureRecognizer()
                        ..onTap = () => Navigator.of(context).pop('privacy'),
                    ),
                    const TextSpan(text: ' را بخوانید.'),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _confirmCtrl,
                contextMenuBuilder: buildAsbTextContextMenu,
                textAlign: TextAlign.center,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  filled: true,
                  fillColor: palette.body,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: BorderSide(color: palette.border),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: BorderSide(color: palette.border),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              FilledButton(
                onPressed: _confirmCtrl.text.trim() == 'حذف'
                    ? () => Navigator.of(context).pop('confirm')
                    : null,
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFFC62828),
                  disabledBackgroundColor:
                      const Color(0xFFC62828).withValues(alpha: 0.45),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 13),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                child: const Text(
                  'حذف همیشگی حساب',
                  style: TextStyle(
                    fontFamily: AsbFonts.ui,
                    fontWeight: FontWeight.w600,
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

class _ProfileStreakLampCard extends StatelessWidget {
  const _ProfileStreakLampCard({
    required this.narrative,
    required this.onTap,
  });

  final AsbStreakNarrative narrative;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    final isLit = narrative.streakDays > 0 && narrative.readToday;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        mouseCursor: SystemMouseCursors.click,
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
          decoration: BoxDecoration(
            color: palette.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isLit
                  ? AsbColors.ochre.withValues(alpha: 0.42)
                  : palette.border,
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  AsbReadingLamp(
                    illumination: narrative.illumination,
                    streakDays: narrative.streakDays,
                    isNewPeak: narrative.isNewPeak,
                    compact: true,
                    size: 54,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          narrative.profileTitle,
                          style: TextStyle(
                            fontFamily: AsbFonts.display,
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: palette.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          narrative.profileSubtitle,
                          maxLines: 2,
                          softWrap: true,
                          style: TextStyle(
                            fontFamily: AsbFonts.ui,
                            fontSize: 12,
                            height: 1.55,
                            color: palette.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  Container(
                    width: 30,
                    height: 30,
                    decoration: BoxDecoration(
                      color: palette.surfaceAlt,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: AsbColors.ochre.withValues(alpha: 0.35),
                      ),
                    ),
                    alignment: Alignment.center,
                    child: AsbAnimatedLeftArrow(
                      size: 15,
                      color: isLit ? AsbColors.ochre : palette.textSecondary,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Divider(
                height: 1,
                color: palette.border.withValues(alpha: 0.55),
              ),
              const SizedBox(height: 8),
              Row(
                children: List.generate(7, (i) {
                  final active = narrative.weekDotsActive[i];
                  final isToday = i == narrative.todayWeekIndex;
                  final label = PersianUtils.jalaliWeekdayShorts[i];
                  return Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 7,
                          height: 7,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: active ? AsbColors.ochre : palette.border,
                            border: isToday && !active
                                ? Border.all(
                                    color: AsbColors.ochre,
                                    width: 1.3,
                                  )
                                : null,
                            boxShadow: isToday
                                ? [
                                    BoxShadow(
                                      color: palette.surface,
                                      spreadRadius: 1.5,
                                    ),
                                    BoxShadow(
                                      color: AsbColors.ochre,
                                      spreadRadius: 2.5,
                                    ),
                                  ]
                                : null,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          label,
                          style: TextStyle(
                            fontFamily: AsbFonts.ui,
                            fontSize: 10.5,
                            fontWeight:
                                isToday ? FontWeight.w600 : FontWeight.w400,
                            color: isToday
                                ? AsbColors.ochre
                                : palette.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  );
                }),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
