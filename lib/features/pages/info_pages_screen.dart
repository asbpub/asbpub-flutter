import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/config/app_config.dart';
import '../../core/providers/core_providers.dart';
import '../../core/theme/asb_tokens.dart';
import '../../shared/widgets/asb_editorial_widgets.dart';

enum AsbInfoPageKind { about, collab, support, privacy }

class AsbInfoPageScreen extends StatelessWidget {
  const AsbInfoPageScreen({super.key, required this.kind});

  final AsbInfoPageKind kind;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    final (title, body, webPath) = switch (kind) {
      AsbInfoPageKind.about => (
          'درباره‌ی نشر اسب',
          'نشر اسب یک نشر مستقل و آنلاین ادبی است که با تمرکز بر ترجمه و انتشار داستان‌های کوتاه، داستان‌های برق‌آسا، داستان‌های بلند، رمان و ناداستان فعالیت می‌کند.\n\nهدف ما ارائه‌ی تجربه‌ی خواندن آرام، دقیق و آراسته برای خوانندگان فارسی‌زبان در سراسر جهان است.',
          '/about',
        ),
      AsbInfoPageKind.collab => (
          'دعوت به همکاری',
          'اگر نویسنده، مترجم، ویراستار یا طراح جلد هستید و مایل به همکاری با نشر اسب هستید، می‌توانید نمونه‌کار و پیشنهاد خود را از بخش «تماس با ما» برای ما بفرستید.\n\nدر نشر اسب، سهم عادلانه‌ی پدیدآورندگان از فروش هر اثر به‌صورت شفاف رعایت می‌شود.',
          '/collab',
        ),
      AsbInfoPageKind.support => (
          'حمایت از نشر اسب',
          'نشر اسب به‌صورت مستقل و با همراهی خوانندگانش پیش می‌رود. خرید آثار، هدیه دادن کتاب به دوستان و حمایت مالی مستقیم، امکان ادامه‌ی ترجمه، ویراستاری و انتشار آثار تازه را فراهم می‌کند.',
          '/support',
        ),
      AsbInfoPageKind.privacy => (
          'حفاظت از اطلاعات خوانندگان',
          'نشر اسب تنها اطلاعات لازم برای ورود به حساب کاربری، نگهداری کتابخانه‌ی شخصی، هم‌گام‌سازی برجسته‌ها و یادداشت‌ها و پیگیری سفارش‌ها را ذخیره می‌کند.\n\nاطلاعات شما هرگز به اشخاص ثالث فروخته یا واگذار نمی‌شود و هر زمان می‌توانید درخواست حذف حساب کاربری خود را ثبت کنید.',
          '/privacy',
        ),
    };

    return Scaffold(
      appBar: const AsbWordmarkHeader(showBack: true),
      body: ListView(
        padding: EdgeInsets.zero,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 48),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontFamily: AsbFonts.display,
                    fontSize: 25,
                    fontWeight: FontWeight.w700,
                    color: palette.textPrimary,
                  ),
                ),
                const SizedBox(height: 10),
                Container(height: 2, color: AsbColors.ochre),
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: palette.surface,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: palette.border),
                  ),
                  child: Text(
                    body,
                    style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                          fontFamily: AsbFonts.primary,
                          height: 1.95,
                        ),
                  ),
                ),
                const SizedBox(height: 16),
                OutlinedButton.icon(
                  onPressed: () {
                    final uri = Uri.parse(AppConfig.resolveSiteUrl(webPath));
                    launchUrl(uri, mode: LaunchMode.externalApplication);
                  },
                  icon: const Icon(Icons.open_in_new_rounded, size: 18),
                  label: const Text('مشاهده‌ی صفحه‌ی کامل در وبگاه'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AsbColors.ochre,
                    side: const BorderSide(color: AsbColors.ochre),
                    padding: const EdgeInsets.symmetric(vertical: 13),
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

class ContactPageScreen extends ConsumerStatefulWidget {
  const ContactPageScreen({super.key});

  @override
  ConsumerState<ContactPageScreen> createState() => _ContactPageScreenState();
}

class _ContactPageScreenState extends ConsumerState<ContactPageScreen> {
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _messageController = TextEditingController();
  bool _busy = false;
  String? _status;
  bool _isError = false;

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _messageController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final name = _nameController.text.trim();
    final email = _emailController.text.trim();
    final message = _messageController.text.trim();
    if (name.isEmpty || email.isEmpty || message.isEmpty) {
      setState(() {
        _isError = true;
        _status = 'لطفاً همه‌ی فیلدها را پر کنید.';
      });
      return;
    }

    setState(() {
      _busy = true;
      _status = null;
      _isError = false;
    });
    try {
      await ref.read(apiClientProvider).postApi(
            '/contact',
            data: {'name': name, 'email': email, 'message': message},
          );
      if (mounted) {
        _messageController.clear();
        setState(() {
          _busy = false;
          _isError = false;
          _status = 'پیام شما با موفقیت برای نشر اسب ارسال شد.';
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _busy = false;
          _isError = true;
          _status = 'ارسال پیام ناموفق بود. دوباره تلاش کنید.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    return Scaffold(
      appBar: const AsbWordmarkHeader(showBack: true),
      body: ListView(
        padding: EdgeInsets.zero,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 48),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'تماس با ما',
                  style: TextStyle(
                    fontFamily: AsbFonts.display,
                    fontSize: 25,
                    fontWeight: FontWeight.w700,
                    color: palette.textPrimary,
                  ),
                ),
                const SizedBox(height: 10),
                Container(height: 2, color: AsbColors.ochre),
                const SizedBox(height: 16),
                TextField(
                  controller: _nameController,
                  decoration: const InputDecoration(
                    labelText: 'نام شما',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _emailController,
                  keyboardType: TextInputType.emailAddress,
                  textDirection: TextDirection.ltr,
                  decoration: const InputDecoration(
                    labelText: 'ایمیل',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _messageController,
                  maxLines: 5,
                  decoration: const InputDecoration(
                    labelText: 'پیام شما',
                    border: OutlineInputBorder(),
                  ),
                ),
                if (_status != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    _status!,
                    style: TextStyle(
                      color:
                          _isError ? AsbColors.danger : const Color(0xFF2E7D32),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: _busy ? null : _submit,
                  style: FilledButton.styleFrom(
                    backgroundColor: AsbColors.ochre,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                  child: _busy
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Text('ارسال پیام'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
