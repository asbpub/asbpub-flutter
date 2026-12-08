import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/asb_tokens.dart';
import '../../core/theme/theme_controller.dart';
import '../../core/utils/persian_utils.dart';
import '../auth/auth_provider.dart';
import '../auth/auth_screen.dart';
import 'profile_service.dart';

class ProfileTabScreen extends ConsumerStatefulWidget {
  const ProfileTabScreen({super.key});

  @override
  ConsumerState<ProfileTabScreen> createState() => _ProfileTabScreenState();
}

class _ProfileTabScreenState extends ConsumerState<ProfileTabScreen> {
  List<UserOrderRecord> _orders = const [];
  bool _newsletter = false;
  bool _loadedExtras = false;

  Future<void> _loadExtras() async {
    if (_loadedExtras) return;
    _loadedExtras = true;
    final svc = ref.read(profileServiceProvider);
    final results = await Future.wait<Object?>([
      svc.fetchOrders(),
      svc.fetchNewsletterStatus(),
    ]);
    if (mounted) {
      setState(() {
        _orders = results[0] as List<UserOrderRecord>;
        _newsletter = results[1] as bool;
      });
    }
  }

  Future<void> _editNameDialog(String currentName) async {
    final controller = TextEditingController(text: currentName);
    final nextName = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text(
          'ویرایش نام نمایشی',
          style: TextStyle(fontFamily: AsbFonts.reading),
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

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authProvider);
    final themeMode = ref.watch(themeModeProvider);
    final palette = context.asb;

    if (!auth.isLoggedIn) {
      _loadedExtras = false;
      return const AuthView();
    }

    Future.microtask(_loadExtras);
    final user = auth.user!;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: palette.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: palette.border),
          ),
          child: Row(
            children: [
              CircleAvatar(
                radius: 28,
                backgroundColor: AsbColors.ochre.withValues(alpha: 0.16),
                child: const Icon(
                  Icons.person_rounded,
                  color: AsbColors.ochre,
                  size: 30,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      auth.displayName,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            fontFamily: AsbFonts.reading,
                            fontWeight: FontWeight.w600,
                          ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      user.email ?? user.phone ?? '',
                      textDirection: TextDirection.ltr,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: palette.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'ویرایش نام',
                onPressed: () => _editNameDialog(auth.displayName),
                icon: const Icon(Icons.edit_outlined, size: 20),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        ListTile(
          tileColor: palette.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(color: palette.border),
          ),
          leading: const Icon(Icons.card_giftcard_rounded, color: AsbColors.ochre),
          title: const Text('دریافت هدیه با کد'),
          trailing: const Icon(Icons.chevron_left_rounded),
          onTap: () => context.push('/gift'),
        ),
        const SizedBox(height: 10),
        SwitchListTile(
          tileColor: palette.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(color: palette.border),
          ),
          title: const Text('خبرنامه‌ی نشر اسب'),
          subtitle: const Text('اطلاع از تازه‌ترین کتاب‌ها و یادداشت‌ها'),
          value: _newsletter,
          activeThumbColor: AsbColors.ochre,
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
        const SizedBox(height: 10),
        SwitchListTile(
          tileColor: palette.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(color: palette.border),
          ),
          title: const Text('حالت شب (تیره)'),
          value: themeMode == ThemeMode.dark,
          activeThumbColor: AsbColors.ochre,
          onChanged: (_) => ref.read(themeModeProvider.notifier).toggle(),
        ),
        if (_orders.isNotEmpty) ...[
          const SizedBox(height: 20),
          Text(
            'سفارش‌های من',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontFamily: AsbFonts.reading,
                  fontWeight: FontWeight.w600,
                ),
          ),
          const SizedBox(height: 10),
          for (final order in _orders)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                tileColor: palette.surface,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                  side: BorderSide(color: palette.border),
                ),
                title: Text(
                  order.slug.isNotEmpty ? order.slug : order.orderCode,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                subtitle: Text(
                  '${order.statusLabel} · ${PersianUtils.formatToman(order.totalAmount)}',
                ),
                trailing: Text(
                  order.orderCode,
                  textDirection: TextDirection.ltr,
                  style: TextStyle(fontSize: 11.5, color: palette.textMuted),
                ),
              ),
            ),
        ],
        const SizedBox(height: 16),
        Text(
          'نشر اسب',
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontFamily: AsbFonts.reading,
                fontWeight: FontWeight.w600,
              ),
        ),
        const SizedBox(height: 8),
        Container(
          decoration: BoxDecoration(
            color: palette.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: palette.border),
          ),
          child: Column(
            children: [
              ListTile(
                leading: const Icon(Icons.info_outline_rounded, size: 20),
                title: const Text('درباره‌ی اسب'),
                trailing: const Icon(Icons.chevron_left_rounded),
                onTap: () => context.push('/about'),
              ),
              Divider(height: 1, color: palette.border),
              ListTile(
                leading: const Icon(Icons.mail_outline_rounded, size: 20),
                title: const Text('تماس با ما'),
                trailing: const Icon(Icons.chevron_left_rounded),
                onTap: () => context.push('/contact'),
              ),
              Divider(height: 1, color: palette.border),
              ListTile(
                leading: const Icon(Icons.handshake_outlined, size: 20),
                title: const Text('دعوت به همکاری'),
                trailing: const Icon(Icons.chevron_left_rounded),
                onTap: () => context.push('/collab'),
              ),
              Divider(height: 1, color: palette.border),
              ListTile(
                leading: const Icon(Icons.favorite_outline_rounded, size: 20),
                title: const Text('حمایت از نشر اسب'),
                trailing: const Icon(Icons.chevron_left_rounded),
                onTap: () => context.push('/support'),
              ),
              Divider(height: 1, color: palette.border),
              ListTile(
                leading: const Icon(Icons.shield_outlined, size: 20),
                title: const Text('حفاظت از اطلاعات خوانندگان'),
                trailing: const Icon(Icons.chevron_left_rounded),
                onTap: () => context.push('/privacy'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        OutlinedButton.icon(
          onPressed: auth.isLoading
              ? null
              : () => ref.read(authProvider.notifier).signOut(),
          icon: const Icon(Icons.logout_rounded, color: AsbColors.danger),
          label: const Text(
            'خروج از حساب کاربری',
            style: TextStyle(color: AsbColors.danger),
          ),
          style: OutlinedButton.styleFrom(
            side: const BorderSide(color: AsbColors.danger),
            padding: const EdgeInsets.symmetric(vertical: 14),
          ),
        ),
      ],
    );
  }
}
