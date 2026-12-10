import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/services/update_service.dart';
import '../../core/theme/asb_tokens.dart';
import '../../core/utils/persian_utils.dart';
import '../../core/providers/catalog_providers.dart';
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
  List<UserOrderRecord> _orders = const [];
  LibrarySnapshot _libStats = const LibrarySnapshot();
  bool _newsletter = false;
  bool _notifications = true;
  bool _loadedExtras = false;

  Future<void> _loadExtras() async {
    if (_loadedExtras) return;
    _loadedExtras = true;
    final svc = ref.read(profileServiceProvider);
    final lib = ref.read(libraryServiceProvider);

    try {
      final prefs = await SharedPreferences.getInstance();
      final notif = prefs.getBool('asb_notifications_enabled') ?? true;
      if (mounted) setState(() => _notifications = notif);
    } catch (_) {}

    final results = await Future.wait<Object?>([
      svc.fetchOrders(),
      svc.fetchNewsletterStatus(),
      lib.loadSnapshot().catchError((_) => const LibrarySnapshot()),
    ]);
    if (mounted) {
      setState(() {
        _orders = results[0] as List<UserOrderRecord>;
        _newsletter = results[1] as bool;
        _libStats = results[2] as LibrarySnapshot;
      });
    }
  }

  Future<void> _editNameDialog(String currentName) async {
    final controller = TextEditingController(text: currentName);
    final nextName = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text(
          'ویرایش اطلاعات حساب',
          style: TextStyle(fontFamily: AsbFonts.display, fontSize: 20),
        ),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: 'نام و نام خانوادگی',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('انصراف'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(controller.text.trim()),
            style: FilledButton.styleFrom(
              backgroundColor: AsbColors.ochre,
              foregroundColor: Colors.white,
            ),
            child: const Text('ذخیره'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (nextName == null || nextName.isEmpty) return;
    final ok = await ref.read(profileServiceProvider).updateDisplayName(nextName);
    if (ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('نام شما به‌روزرسانی شد.')),
      );
    }
  }

  void _openTransactionsSheet() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final palette = ctx.asb;
        return Container(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(ctx).size.height * 0.72,
          ),
          decoration: BoxDecoration(
            color: palette.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
          ),
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(height: 10),
                Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                    color: palette.border,
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          'تراکنش‌ها و سفارش‌ها',
                          style: TextStyle(
                            fontFamily: AsbFonts.display,
                            fontSize: 21,
                            color: palette.textPrimary,
                          ),
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.of(ctx).pop(),
                        icon: const Icon(Icons.close_rounded),
                      ),
                    ],
                  ),
                ),
                Divider(height: 1, color: palette.border),
                Flexible(
                  child: _orders.isEmpty
                      ? Padding(
                          padding: const EdgeInsets.all(24),
                          child: Text(
                            'هنوز تراکنشی ثبت نشده است.',
                            style: TextStyle(color: palette.textMuted),
                          ),
                        )
                      : ListView.separated(
                          shrinkWrap: true,
                          padding: const EdgeInsets.all(16),
                          itemCount: _orders.length,
                          separatorBuilder: (_, _) =>
                              const SizedBox(height: 10),
                          itemBuilder: (_, index) {
                            final order = _orders[index];
                            return ListTile(
                              tileColor: palette.body,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                                side: BorderSide(color: palette.border),
                              ),
                              title: Text(
                                order.slug.isNotEmpty
                                    ? order.slug
                                    : order.orderCode,
                                style: const TextStyle(
                                  fontFamily: AsbFonts.primary,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              subtitle: Text(
                                '${order.statusLabel} · ${PersianUtils.formatToman(order.totalAmount)}',
                              ),
                              trailing: Text(
                                order.orderCode,
                                textDirection: TextDirection.ltr,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: palette.textMuted,
                                ),
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authProvider);
    final palette = context.asb;

    if (!auth.isLoggedIn) {
      _loadedExtras = false;
      return AsbPullToRefresh(
        onRefresh: () => ref.read(catalogProvider.notifier).refresh(),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.zero,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 72, 24, 56),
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

    Future.microtask(_loadExtras);
    final user = auth.user!;
    final displayName = auth.displayName;
    final initial =
        displayName.isNotEmpty ? displayName.characters.first : 'ا';
    final phone = user.phone?.trim() ?? '';
    final email = user.email?.trim() ?? '';
    final joinedRaw = user.createdAt.split('T').first;

    return AsbPullToRefresh(
      onRefresh: () async {
        _loadedExtras = false;
        await _loadExtras();
        await ref.read(catalogProvider.notifier).refresh();
      },
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.zero,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
        // 1. `.account-hero` Card (matches step_54_shot_1.png)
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
              // Line-art bookshelf + live clock + plants SVG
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
                      width: 58,
                      height: 58,
                      padding: const EdgeInsets.all(3),
                      decoration: BoxDecoration(
                        color: palette.surface,
                        shape: BoxShape.circle,
                        border: Border.all(color: AsbColors.ochre, width: 1.5),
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
                            fontSize: 25,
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
                        fontFamily: AsbFonts.primary,
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                        color: palette.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 10),
                    if (joinedRaw.isNotEmpty)
                      _IdentityMetaRow(
                        icon: Icons.calendar_today_outlined,
                        value:
                            'عضو از ${PersianUtils.toPersianDigits(joinedRaw)}',
                      ),
                    if (phone.isNotEmpty)
                      _IdentityMetaRow(
                        icon: Icons.phone_android_rounded,
                        value: PersianUtils.toLocalIranPhone(phone),
                        ltr: true,
                      ),
                    if (email.isNotEmpty)
                      _IdentityMetaRow(
                        icon: Icons.email_outlined,
                        value: email,
                        ltr: true,
                      ),
                    const SizedBox(height: 16),

                    // 2x2 Stat Grid
                    GridView.count(
                      crossAxisCount: 2,
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      mainAxisSpacing: 10,
                      crossAxisSpacing: 10,
                      childAspectRatio: 1.65,
                      children: [
                        _ProfileStatBox(
                          value: PersianUtils.toPersianDigits(
                            _libStats.ownedSlugs.length,
                          ),
                          label: 'کتاب‌های من',
                        ),
                        _ProfileStatBox(
                          value: PersianUtils.toPersianDigits(
                            _libStats.highlightsCount + _libStats.notesCount,
                          ),
                          label: 'یادداشت و برجسته‌ها',
                        ),
                        _ProfileStatBox(
                          value: PersianUtils.toPersianDigits(
                            _libStats.myGifts.length,
                          ),
                          label: 'هدیه‌ها',
                        ),
                        _ProfileStatBox(
                          value: PersianUtils.toPersianDigits(
                            _libStats.myComments.length,
                          ),
                          label: 'دیدگاه‌ها',
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),

                    // Action Buttons Row
                    Row(
                      children: [
                        Expanded(
                          child: FilledButton(
                            onPressed: () => _editNameDialog(displayName),
                            style: FilledButton.styleFrom(
                              backgroundColor: AsbColors.ochre,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 12),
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
                              side: const BorderSide(color: AsbColors.ochre),
                              padding: const EdgeInsets.symmetric(vertical: 12),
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
                      child: OutlinedButton(
                        onPressed: auth.isLoading
                            ? null
                            : () => ref.read(authProvider.notifier).signOut(),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AsbColors.danger,
                          side: BorderSide(
                            color: AsbColors.danger.withValues(alpha: 0.65),
                          ),
                          padding: const EdgeInsets.symmetric(vertical: 11),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        child: const Text(
                          'خروج از حساب',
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
              ),
            ],
          ),
        ),

        // 2. Grouped Section: حساب (matches step_54_shot_2.png)
        const SizedBox(height: 22),
        _SectionCaption(title: 'حساب'),
        const SizedBox(height: 8),
        _GroupedSettingsCard(
          children: [
            _SettingsRowTile(
              icon: Icons.person_outline_rounded,
              title: 'اطلاعات حساب',
              onTap: () => _editNameDialog(displayName),
            ),
            Divider(height: 1, color: palette.border),
            _SettingsRowTile(
              icon: Icons.receipt_long_outlined,
              title: 'تراکنش‌ها',
              onTap: _openTransactionsSheet,
            ),
            Divider(height: 1, color: palette.border),
            _SettingsRowTile(
              icon: Icons.card_giftcard_outlined,
              title: 'دریافت هدیه با کد',
              onTap: () => context.push('/gift'),
            ),
          ],
        ),

        // 3. Grouped Section: اعلان‌ها
        const SizedBox(height: 20),
        _SectionCaption(title: 'اعلان‌ها'),
        const SizedBox(height: 8),
        _GroupedSettingsCard(
          children: [
            SwitchListTile(
              secondary: const Icon(
                Icons.notifications_none_rounded,
                color: AsbColors.ochre,
                size: 21,
              ),
              title: const Text(
                'دریافت اعلان‌ها',
                style: TextStyle(
                  fontFamily: AsbFonts.ui,
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                ),
              ),
              value: _notifications,
              activeThumbColor: Colors.white,
              activeTrackColor: AsbColors.ochre,
              onChanged: (next) async {
                setState(() => _notifications = next);
                try {
                  final prefs = await SharedPreferences.getInstance();
                  await prefs.setBool('asb_notifications_enabled', next);
                } catch (_) {}
              },
            ),
            Divider(height: 1, color: palette.border),
            SwitchListTile(
              secondary: const Icon(
                Icons.mark_email_unread_outlined,
                color: AsbColors.ochre,
                size: 21,
              ),
              title: const Text(
                'خبرنامه',
                style: TextStyle(
                  fontFamily: AsbFonts.ui,
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                ),
              ),
              value: _newsletter,
              activeThumbColor: Colors.white,
              activeTrackColor: AsbColors.ochre,
              onChanged: (next) async {
                setState(() => _newsletter = next);
                try {
                  final updated = await ref
                      .read(profileServiceProvider)
                      .toggleNewsletter(next);
                  if (mounted) setState(() => _newsletter = updated);
                } catch (_) {}
              },
            ),
          ],
        ),

        // 4. Grouped Section: نشر اسب
        const SizedBox(height: 20),
        _SectionCaption(title: 'نشر اسب'),
        const SizedBox(height: 8),
        _GroupedSettingsCard(
          children: [
            _SettingsRowTile(
              icon: Icons.favorite_border_rounded,
              title: 'حمایت',
              onTap: () => context.push('/support'),
            ),
            Divider(height: 1, color: palette.border),
            _SettingsRowTile(
              icon: Icons.mail_outline_rounded,
              title: 'ارتباط با ما',
              onTap: () => context.push('/contact'),
            ),
            Divider(height: 1, color: palette.border),
            _SettingsRowTile(
              icon: Icons.shield_outlined,
              title: 'حریم خصوصی',
              onTap: () => context.push('/privacy'),
            ),
            Divider(height: 1, color: palette.border),
            _SettingsRowTile(
              icon: Icons.info_outline_rounded,
              title: 'درباره‌ی نشر اسب',
              onTap: () => context.push('/about'),
            ),
          ],
        ),
        const SizedBox(height: 18),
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
                child: Center(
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
                          color: AsbColors.ochre,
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
                width: w * (60 / 600) * secFraction,
                height: h * (2 / 146),
                child: Container(
                  decoration: BoxDecoration(
                    color: AsbColors.ochre,
                    borderRadius: BorderRadius.circular(1),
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
    required this.icon,
    required this.value,
    this.ltr = false,
  });

  final IconData icon;
  final String value;
  final bool ltr;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    return Padding(
      padding: const EdgeInsets.only(bottom: 5),
      child: Row(
        children: [
          Icon(icon, size: 15, color: AsbColors.ochre),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              value,
              textDirection: ltr ? TextDirection.ltr : null,
              textAlign: ltr ? TextAlign.right : null,
              style: TextStyle(
                fontFamily: AsbFonts.primary,
                fontSize: 13,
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
  const _ProfileStatBox({required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      decoration: BoxDecoration(
        color: palette.body.withValues(alpha: 0.65),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: palette.border),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            value,
            style: const TextStyle(
              fontFamily: AsbFonts.display,
              fontSize: 22,
              fontWeight: FontWeight.w400,
              color: AsbColors.ochre,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: AsbFonts.ui,
              fontSize: 11.5,
              color: palette.textSecondary,
            ),
          ),
        ],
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
          fontSize: 13,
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
    return Container(
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: palette.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(children: children),
    );
  }
}

class _SettingsRowTile extends StatelessWidget {
  const _SettingsRowTile({
    required this.icon,
    required this.title,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    return ListTile(
      leading: Icon(icon, size: 20, color: AsbColors.ochre),
      title: Text(
        title,
        style: TextStyle(
          fontFamily: AsbFonts.ui,
          fontSize: 14,
          fontWeight: FontWeight.w500,
          color: palette.textPrimary,
        ),
      ),
      trailing: Icon(
        Icons.chevron_left_rounded,
        color: palette.textMuted,
      ),
      onTap: onTap,
    );
  }
}
