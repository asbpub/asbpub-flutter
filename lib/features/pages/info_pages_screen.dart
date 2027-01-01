import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import '../shell/desktop_top_bar.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/providers/core_providers.dart';
import '../../core/theme/asb_tokens.dart';
import '../../shared/widgets/asb_editorial_widgets.dart';
import '../../shared/widgets/asb_icons.dart';
import '../../shared/widgets/asb_text_context_menu.dart';
import '../../shared/widgets/asb_toast.dart';
import '../auth/auth_modal.dart';
import '../auth/auth_provider.dart';

enum AsbInfoPageKind { about, collab, support, privacy, terms }

const _collabFormUrl =
    'https://docs.google.com/forms/d/e/1FAIpQLSe0zTNlCKoeumO1bMlDun-NpbD3uEr4m0-mJlcwGLImHGy_Ig/viewform';
const _telegramContactUrl = 'https://t.me/asb_pub_contact';

class AsbInfoPageScreen extends StatelessWidget {
  const AsbInfoPageScreen({super.key, required this.kind});

  final AsbInfoPageKind kind;

  @override
  Widget build(BuildContext context) {
    return switch (kind) {
      AsbInfoPageKind.collab => const _CollabPage(),
      AsbInfoPageKind.privacy => const _PrivacyPage(),
      AsbInfoPageKind.terms => const _TermsPage(),
      AsbInfoPageKind.about => const _AboutPage(),
      AsbInfoPageKind.support => const _SupportInfoPage(),
    };
  }
}

class _NarrowInfoScaffold extends StatelessWidget {
  const _NarrowInfoScaffold({
    required this.iconSvg,
    required this.title,
    required this.children,
  });

  final String iconSvg;
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    final compact = MediaQuery.sizeOf(context).width <= 600;
    const double bottomPad = AsbSpacing.screenBottomClearance;
    return Scaffold(
      appBar: asbAdaptiveWordmarkHeader(context, showBack: true),
      body: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          compact ? 16 : 20,
          (compact ? 24 : 40) + asbDesktopHeaderTopInset(context),
          compact ? 16 : 20,
          bottomPad,
        ),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _AsbPageHeader(iconSvg: iconSvg, title: title),
                Container(
                  padding: compact
                      ? const EdgeInsets.symmetric(horizontal: 18, vertical: 22)
                      : const EdgeInsets.symmetric(
                          horizontal: 34,
                          vertical: 32,
                        ),
                  decoration: BoxDecoration(
                    color: palette.surface,
                    borderRadius: BorderRadius.circular(
                      compact ? 14 : AsbSpacing.radiusLg,
                    ),
                    border: Border.all(color: palette.border),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: children,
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

class _AsbPageHeader extends StatelessWidget {
  const _AsbPageHeader({
    required this.iconSvg,
    required this.title,
  });

  final String iconSvg;
  final String title;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    final compact = MediaQuery.sizeOf(context).width <= 600;
    return Container(
      margin: EdgeInsets.only(bottom: compact ? 24 : 30),
      padding: EdgeInsets.only(bottom: compact ? 12 : 15),
      decoration: const BoxDecoration(
        border: Border(
          bottom: BorderSide(color: AsbColors.ochre, width: 2),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          AsbSvgIcon(
            iconSvg,
            size: compact ? 26 : 32,
            color: AsbColors.ochre,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              title,
              style: TextStyle(
                fontFamily: AsbFonts.display,
                fontSize: compact ? 21.6 : 28.8,
                fontWeight: FontWeight.w700,
                height: 1.5,
                color: palette.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ProseParagraph extends StatelessWidget {
  const _ProseParagraph({
    this.text,
    this.spans,
    this.bottomMargin = 22.4,
  }) : assert(text != null || spans != null);

  final String? text;
  final List<InlineSpan>? spans;
  final double bottomMargin;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    final style = TextStyle(
      fontFamily: AsbFonts.primary,
      fontSize: 17.28,
      height: 2.15,
      color: palette.textPrimary,
    );
    return Padding(
      padding: EdgeInsets.only(bottom: bottomMargin),
      child: spans != null
          ? Text.rich(
              TextSpan(style: style, children: spans),
              textAlign: TextAlign.justify,
            )
          : Text(
              text!,
              textAlign: TextAlign.justify,
              style: style,
            ),
    );
  }
}

class _CollabPage extends StatelessWidget {
  const _CollabPage();

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    final headingStyle = TextStyle(
      fontFamily: AsbFonts.display,
      fontSize: 18.4,
      fontWeight: FontWeight.w700,
      height: 1.6,
      color: AsbColors.ochre,
    );

    return _NarrowInfoScaffold(
      iconSvg: AsbIcons.collabHandshake,
      title: 'همکاری با ما',
      children: [
        const _ProseParagraph(
          text:
              'نشر اسب بستری است برای انتشار آثار گُلچین‌شده در حوزه‌های رمان، داستان کوتاه، داستان برق‌آسا و ناداستان. در بخش تألیف در پی کشف صدای اصیل نویسنده‌ایم و می‌خواهیم حضور زنده و تپنده‌ی او را در متن لمس کنیم. در بخش ترجمه نیز دقت و وفاداری به متن مبدأ، نثر فارسی روان و طبیعی، و رعایت بالاترین استانداردهای ویرایشی ملاک ماست.',
        ),
        const _ProseParagraph(
          text:
              'در نشر اسب پیش از هر چیز خود اثر اهمیت دارد. ما آثار را مستقل از سابقه‌ی پدیدآورندگان و صرفاً بر اساس کیفیت ادبی و تناسب آن با خط‌مشی نشر بررسی می‌کنیم.',
        ),
        const _ProseParagraph(
          text:
              'پیش از ارسال فایل از طریق «فرم ارسال اثر»، لطفاً موارد زیر را با دقت مطالعه کنید.',
        ),
        Padding(
          padding: const EdgeInsets.only(top: 16, bottom: 14.4),
          child: Text('۱. ساختار انتشار اثر', style: headingStyle),
        ),
        const _ProseParagraph(
          text: 'سیاست انتشار در نشر اسب بر اساس نوع اثر تعیین می‌شود.',
        ),
        const _GuidelinesBulletList(
          items: [
            (
              'آثار الکترونیکی رایگان: ',
              'تک‌داستان‌های برق‌آسا، داستان‌های کوتاه، ناداستان‌ها و مطالب مجله در صورت تمایل پدیدآورنده و با هدف دسترسی آزاد مخاطبان، به صورت رایگان در وبگاه منتشر می‌شوند. برای آثار بخش رایگان حق‌التألیف یا حق‌الترجمه‌ای پرداخت نمی‌شود و ارسال اثر برای این بخش به معنای پذیرش این شرط است.',
            ),
            (
              'آثار الکترونیکی فروشی: ',
              'رمان‌ها، داستان‌های بلند، مجموعه‌داستان‌های کوتاه و برق‌آسا، مجموعه‌ناداستان‌ها و تمامی آثار کوتاه یا مستقلی که پدیدآورنده‌شان انتشار رایگان را انتخاب نکرده باشد، به صورت کتاب الکترونیکی و با توافق مالی میان نشر و پدیدآورنده عرضه می‌شوند.',
            ),
            (
              'نسخه‌ی چاپی: ',
              'برای رمان و مجموعه‌ها امکان انتشار نسخه‌ی چاپی به صورت چاپ برحسب تقاضا (Print on Demand) نیز وجود خواهد داشت که شرایط آن در مراحل بعدی هماهنگ می‌شود.',
            ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.only(top: 12.8, bottom: 14.4),
          child: Text('۲. معیارهای ویرایشی و آماده‌سازی متن', style: headingStyle),
        ),
        const _ProseParagraph(
          text:
              'امیدواریم آثاری که برای بررسی ارسال می‌شوند، حداقل‌های زیر را دارا باشند:',
        ),
        const _GuidelinesBulletList(
          items: [
            (
              'پاکیزگی متن: ',
              'انتظار می‌رود فایل ارسالی تمیز، بازخوانی‌شده و بدون غلط‌های فاحش املایی یا تایپی باشد.',
            ),
            (
              'رسم‌الخط: ',
              'معیار و مبنای ما در نشر اسب، «شیوه‌نامه‌ی فرهنگستان زبان و ادب فارسی» است. بنابراین فایل‌های خود را بر این اساس تنظیم و ارسال کنید. آثاری که از نظر نگارشی نیازمند بازنویسی اساسی باشند در مرحله‌ی نخست بررسی نخواهند شد.',
            ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.only(top: 12.8, bottom: 14.4),
          child: Text('۳. اطلاعات و مشخصات موردنیاز', style: headingStyle),
        ),
        const _ProseParagraph(
          text:
              'لطفاً اثر خود را در قالب فایل Word ارسال کنید. متن ارسالی باید یک‌پارچه باشد و در صفحه‌ی نخست آن موارد زیر به روشنی درج شوند:',
        ),
        const _GuidelinesBulletList(
          items: [
            (
              'مشخصات پدیدآورنده: ',
              'نام کامل نویسنده‌ی اثر تألیفی. در آثار ترجمه‌شده، ذکر نام دقیق نویسنده‌ی اصلی و مترجم ضروری است.',
            ),
            (
              'خلاصه‌ی اثر: ',
              'ارائه‌ی شرحی کوتاه و چند خطی از پیرنگ داستان، رمان یا ایده‌ی اصلی جستار.',
            ),
            (
              'متن اصلی (ویژه‌ی ترجمه‌ها): ',
              'در صورتی که اثر شما ترجمه است، فایل یا پیوند متن مبدأ را نیز همراه فایل ترجمه ارسال کنید تا امکان تطبیق و ارزیابی دقیق‌تر برای ویراستاران ما فراهم شود.',
            ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.only(top: 12.8, bottom: 14.4),
          child: Text('۴. زمان‌بندی بررسی آثار', style: headingStyle),
        ),
        const _ProseParagraph(
          text:
              'پس از دریافت فایل، روند ارزیابی ادبی و ساختاری متن آغاز می‌شود. اعلام نتیجه‌ی اولیه (پذیرش یا رد اثر)، بسته به حجم آثار دریافتی، معمولاً دو تا سه ماه زمان خواهد برد.',
        ),
        Padding(
          padding: const EdgeInsets.only(top: 16, bottom: 14.4),
          child: Text('۵. قرارداد و حقوق مادی', style: headingStyle),
        ),
        const _ProseParagraph(
          text:
              'برای آثاری که پس از ارزیابی نهایی برای انتشار پذیرفته شوند قرارداد رسمی و مجزایی تنظیم خواهد شد. در این قرارداد جزئیات مربوط به حقوق و تعهدات طرفین، شیوه‌ی انتشار اثر و در صورت انتشار آثار فروشی نحوه‌ی همکاری و حقوق مادی، به صورت شفاف مشخص خواهد شد. ارسال اثر برای بررسی به منزله‌ی واگذاری حقوق مادی یا معنوی آن به نشر اسب نیست و تمامی حقوق اثر تا زمان امضای قرارداد نزد پدیدآورنده محفوظ خواهد بود.',
          bottomMargin: 0,
        ),
        Container(
          margin: const EdgeInsets.only(top: 56),
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 40),
          decoration: BoxDecoration(
            color: palette.body,
            border: Border.all(color: palette.border),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            children: [
              Container(
                width: 80,
                height: 80,
                margin: const EdgeInsets.only(bottom: 24),
                decoration: BoxDecoration(
                  color: palette.body,
                  shape: BoxShape.circle,
                  border: Border.all(color: palette.border),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x08000000),
                      blurRadius: 12,
                      offset: Offset(0, 4),
                    ),
                  ],
                ),
                alignment: Alignment.center,
                child: const AsbSvgIcon(
                  AsbIcons.collabDoc,
                  size: 42,
                  color: AsbColors.ochre,
                ),
              ),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 460),
                child: Text(
                  'برای ارسال اثر و بارگذاری فایل‌ها، از فرم اختصاصی نشر اسب در بستر گوگل فرم استفاده کنید:',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: AsbFonts.primary,
                    fontSize: 15.68,
                    height: 1.9,
                    color: palette.textSecondary,
                  ),
                ),
              ),
              const SizedBox(height: 32),
              Material(
                color: AsbColors.ochre,
                borderRadius: BorderRadius.circular(AsbSpacing.radiusMd),
                child: InkWell(
                  mouseCursor: SystemMouseCursors.click,
                  borderRadius: BorderRadius.circular(AsbSpacing.radiusMd),
                  onTap: () => launchUrl(
                    Uri.parse(_collabFormUrl),
                    mode: LaunchMode.externalApplication,
                  ),
                  child: const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 32, vertical: 12.8),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          'ورود به فرم ارسال اثر',
                          style: TextStyle(
                            fontFamily: AsbFonts.primary,
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                        SizedBox(width: 8),
                        AsbSvgIcon(
                          AsbIcons.externalLink,
                          size: 18,
                          color: Colors.white,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _GuidelinesBulletList extends StatelessWidget {
  const _GuidelinesBulletList({required this.items});

  final List<(String lead, String body)> items;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    final textStyle = TextStyle(
      fontFamily: AsbFonts.primary,
      fontSize: 17.28,
      height: 2.15,
      color: palette.textPrimary,
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 25.6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < items.length; i++)
            Padding(
              padding: EdgeInsetsDirectional.only(
                start: 10,
                bottom: i == items.length - 1 ? 0 : 14.4,
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 15, left: 10),
                    child: Container(
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(
                        color: palette.textPrimary,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
                  Expanded(
                    child: Text.rich(
                      TextSpan(
                        style: textStyle,
                        children: [
                          TextSpan(
                            text: items[i].$1,
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          TextSpan(text: items[i].$2),
                        ],
                      ),
                      textAlign: TextAlign.justify,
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

class _PrivacySectionData {
  const _PrivacySectionData({
    required this.iconSvg,
    required this.title,
    required this.items,
  });

  final String iconSvg;
  final String title;
  final List<String> items;
}

const _privacySections = <_PrivacySectionData>[
  _PrivacySectionData(
    iconSvg: AsbIcons.privacyIdCard,
    title: '۱. چه اطلاعاتی از شما نگه می‌داریم',
    items: [
      'هنگام ساخت حساب کاربری یا ورود، نشانی ایمیل، شماره‌ی همراه و نام انتخابی شما ذخیره می‌شوند.',
      'وضعیت مطالعه، نشان‌دارها، برجسته‌ها، یادداشت‌ها و تنظیمات مطالعه‌ی شما در پایگاه داده‌ی وبگاه نگه‌داری می‌شوند.',
      'اطلاعات سفارش‌ها، کارت‌های هدیه، دیدگاه‌ها، اشتراک خبرنامه و تنظیمات دریافت اعلان‌ها نیز ذخیره می‌شوند.',
      'برای شمارش بازدیدها و تعداد مطالعه‌ی آثار، نشانی IP و یک شناسه‌ی تصادفی دستگاه ثبت می‌شوند (مشخصات مرورگر نیز تنها به صورت لحظه‌ای برای تشخیص ربات‌ها بررسی می‌شود و ذخیره نمی‌شود).',
    ],
  ),
  _PrivacySectionData(
    iconSvg: AsbIcons.privacyHelpCircle,
    title: '۲. چرا این اطلاعات را نگه می‌داریم',
    items: [
      'داده‌های کتاب‌خانه برای نمایش قفسه‌ها، ثبت محل ادامه‌ی مطالعه و همگام‌سازی اطلاعات میان دستگاه‌های شما به کار می‌روند.',
      'اطلاعات سفارش‌ها برای پیگیری پرداخت، فعال‌سازی دسترسی به آثار خریداری‌شده و امور حسابداری نگه‌داری می‌شوند.',
      'دیدگاه‌ها برای نمایش در بخش گفت‌وگوها و فراهم شدن امکان پاسخ‌گویی پدیدآورندگان ثبت می‌شوند.',
      'نشانی ایمیل و شماره‌ی همراه برای احراز هویت امن (ارسال کد تأیید ورود)، بازیابی حساب کاربری، اطلاع‌رسانی‌های ضروری و خبرنامه استفاده می‌شوند.',
    ],
  ),
  _PrivacySectionData(
    iconSvg: AsbIcons.privacyUsersAccess,
    title: '۳. چه کسانی به این اطلاعات دسترسی دارند',
    items: [
      'اطلاعات حساب‌های کاربری و کتاب‌خانه‌ی شما نزد سرویس‌دهندگان فنی وبگاه (پایگاه داده و کلادفلر) نگه‌داری می‌شوند و جز برای کارکردهای خود وبگاه (مانند ارسال اطلاعات به تلگرام نشر یا ارسال دیدگاه برای پدیدآورنده)، در اختیار شخص یا مجموعه‌ی دیگری قرار نمی‌گیرند.',
      'برای ارسال کدهای تأیید ورود و احراز هویت پیامکی، از زیرساخت ارتباطی سامانه‌ی پیامکی (sms.ir) استفاده می‌شود و شماره‌ی همراه شما صرفاً برای ارسال پیامک کد تأیید در اختیار این سامانه قرار می‌گیرد.',
      'وبگاه برای نمایش درست محتوا و اعتبارسنجی قانونی، از زیرساخت‌های استاندارد وب و سامانه‌ی «ای‌نماد» استفاده می‌کند.',
      'اعلان‌های مرورگر از طریق سرویس گوگل فرستاده می‌شوند؛ هم‌چنین پیام‌های ثبت‌نام (به همراه نام، نشانی ایمیل یا شماره‌ی همراه)، رسیدهای پرداخت، تأیید کارت هدیه و فرم ارتباط با ما (به همراه نام و ایمیل) و دیدگاه‌ها (به همراه نام، متن و نسخه‌ی درهم‌شده‌ی نشانی IP) به تلگرام نشر می‌روند و هر دیدگاه پس از تأیید، با نام نویسنده‌ی دیدگاه و متن آن برای پدیدآورنده‌ی همان اثر نیز ارسال می‌شود.',
      'تأیید پرداخت کارت‌به‌کارت و پی‌پال از طریق ربات تلگرام نشر اسب انجام می‌گیرد.',
    ],
  ),
  _PrivacySectionData(
    iconSvg: AsbIcons.privacyClock,
    title: '۴. این اطلاعات را چه مدت نگه می‌داریم',
    items: [
      'اطلاعات حساب کاربری و کتاب‌خانه تا زمانی که حسابتان را حذف نکنید باقی می‌مانند.',
      'دیدگاه‌ها تا زمانی که خودتان یا نشر آن‌ها را پاک نکنید در وبگاه می‌مانند و ایمیل خبرنامه نیز تا زمان لغو عضویت نگه‌داری می‌شود.',
      'نشانی IP خام ثبت‌شده همراه دیدگاه‌ها و اطلاعات مسدودسازی‌های امنیتی برای جلوگیری از هرزنامه و سوءاستفاده، حداکثر تا سی روز نگه‌داری و سپس پاک می‌شوند، اما نسخه‌ی درهم‌شده‌ی برگشت‌ناپذیر نشانی IP در کنار خود دیدگاه باقی می‌ماند.',
      'شمارنده‌ی بازدید هر اثر، نشانی IP و یک شناسه‌ی تصادفی دستگاه را تا زمان ثبت بازدیدهای بعدی و بدون تاریخ انقضای مشخص نگه می‌دارد.',
      'برای حفاظت از اطلاعات و امکان بازیابی در برابر خطاهای فنی، چهار نسخه‌ی پشتیبان هفتگی کامل از پایگاه داده نگه‌داری می‌شود و نسخه‌های قدیمی‌تر نیز در تاریخچه‌ی همان محل باقی می‌مانند؛ بنابراین پس از حذف حساب کاربری، داده‌های آن در نسخه‌های پشتیبان پیشین هم‌چنان وجود خواهند داشت.',
    ],
  ),
  _PrivacySectionData(
    iconSvg: AsbIcons.privacyCreditCard,
    title: '۵. خرید، پرداخت و سابقه‌ی مالی',
    items: [
      'در هر سفارش، شناسه‌ی اثر و قیمت آن در زمان خرید، کد پیگیری، مبلغ کل، وضعیت سفارش، روش پرداخت و تاریخ خرید ثبت و برای امور حسابداری نگه‌داری می‌شوند.',
      'شماره‌ی کارت بانکی شما در سفارش‌ها ذخیره نمی‌شود.',
      'اگر از پدیدآورندگان نشر باشید، نام، شناسه‌ی تلگرام و شماره‌ی کارت بانکی شما صرفاً برای تسویه‌حساب و پرداخت سهم فروش نگه‌داری می‌شوند.',
      'نامی که هنگام پرداخت وارد می‌کنید، تنها برای تطبیق تراکنش به کار می‌رود و حداکثر تا ۲۴ ساعت نگه‌داری می‌شود.',
    ],
  ),
  _PrivacySectionData(
    iconSvg: AsbIcons.privacyCommentGift,
    title: '۶. دیدگاه‌ها، کارت‌های هدیه و خبرنامه',
    items: [
      'هر دیدگاه به همراه نام ثبت‌شده و متن آن در بخش دیدگاه‌های وبگاه ذخیره می‌شود. اگر می‌خواهید دیدگاه‌ها و پاسخ‌های زیر آن‌ها هم پاک شوند، پیش از حذف حساب کاربری و در همان مرورگری که دیدگاه را با آن نوشته‌اید (چون کد حذف در همان مرورگر ذخیره می‌شود)، دکمه‌ی «حذف» را در زیر همان دیدگاه‌ها بزنید.',
      'اطلاعات کارت هدیه شامل نام فرستنده و گیرنده و ایمیل گیرنده (در صورت ثبت شدن) نگه‌داری می‌شوند، اما با حذف حساب کاربری، ارتباط این کارت‌ها با حساب شما قطع می‌شود.',
      'اطلاعات کارت هدیه (نام و ایمیل یا شماره‌ی گیرنده) تا ۳۰ روز پس از صدور کارت نگه‌داری و پس از آن حذف می‌شود.',
    ],
  ),
  _PrivacySectionData(
    iconSvg: AsbIcons.privacyTrash,
    title: '۷. حذف حساب کاربری',
    items: [
      'با حذف حساب کاربری، نام، شماره‌ی همراه، نشانی ایمیل و مشخصات فردی، وضعیت مطالعه، نشان‌دارها، برجسته‌ها، یادداشت‌ها، تنظیمات و اعلان‌ها از حساب کاربری و پایگاه داده‌ی فعال وبگاه پاک می‌شوند و دسترسی شما به آثار خریداری‌شده نیز به طور برگشت‌ناپذیر قطع می‌شود.',
      'سوابق مالی سفارش‌ها، دیدگاه‌های عمومی، کارت‌های هدیه و تاریخچه‌ی عملیات آن‌ها (مانند نام ویرایش‌کننده یا لغوکننده)، اطلاعات پدیدآورندگان (نام، شناسه‌ی تلگرام و شماره‌ی کارت بانکی)، اشتراک خبرنامه، پیام‌های فرستاده‌شده به تلگرام، نسخه‌های پشتیبان و داده‌های شمارنده‌ی مطالعه‌ی آثار (شامل نشانی IP و شناسه‌ی تصادفی دستگاه) با حذف حساب کاربری پاک نمی‌شوند.',
      'گزارش سیستمی حذف حساب، بدون نام و ایمیل شما نگه‌داری می‌شود؛ گزارش‌های ارسال‌شده (شامل گزارش‌های تغییر نام کاربری) پس از سی روز و گزارش‌هایی که ارسال آن‌ها با خطا مواجه شده باشد پس از نود روز خودکار پاک می‌شوند.',
    ],
  ),
  _PrivacySectionData(
    iconSvg: AsbIcons.privacyPhoneDevice,
    title: '۸. کوکی‌ها و حافظه‌ی محلی',
    items: [
      'مرورگر شما اطلاعات ورود به حساب، تنظیمات مطالعه، کتاب‌خانه، نشان‌دارها و برجسته‌ها را در حافظه‌ی محلی دستگاهتان نگه می‌دارد تا در مراجعه‌های بعدی، تجربه‌ی راحت‌تری داشته باشید.',
      'آثاری که برای مطالعه‌ی آفلاین دریافت می‌کنید در حافظه‌ی مرورگر شما ذخیره می‌شوند تا بدون اتصال به اینترنت هم بتوانید آن‌ها را بخوانید.',
      'با حذف حساب کاربری، حافظه‌ی محلی مرورگر تنها در همان دستگاه فعلی پاک می‌شود و اطلاعات دستگاه‌های دیگرتان از راه دور پاک نخواهد شد؛ بنابراین اگر در دستگاه دیگری هم وارد حسابتان شده باشید، نسخه‌ی آفلاین تا زمان اتصال دوباره به اینترنت در آن باقی می‌ماند.',
    ],
  ),
  _PrivacySectionData(
    iconSvg: AsbIcons.privacyEnvelope,
    title: '۹. تماس با ما',
    items: [
      'اگر درباره‌ی اطلاعات حساب خود پرسشی دارید، می‌توانید از صفحه‌ی «ارتباط با ما» و در صورت وارد نشدن به حساب کاربری، مستقیم از پیام‌گیر تلگرام نشر اسب استفاده کنید.',
      'پیام‌هایی که از طریق فرم ارتباط با ما می‌فرستید، به همراه نام، موضوع پیام و نشانی ایمیل حساب کاربری (برای فراهم شدن امکان پاسخ‌گویی) برای بخش پشتیبانی نشر اسب ارسال می‌شوند.',
    ],
  ),
];

class _PrivacyPage extends StatelessWidget {
  const _PrivacyPage();

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    final compact = MediaQuery.sizeOf(context).width <= 600;
    final contentTop = compact ? 4.0 : 6.0;
    final sectionBottom = compact ? 32.0 : 42.0;
    final titleGap = compact ? 8.0 : 10.0;
    final titleBottom = compact ? 14.0 : 18.0;
    final titleSize = compact ? 16.8 : 18.88;
    final iconSize = compact ? 22.0 : 26.0;
    final listSize = compact ? 16.0 : 16.96;
    final listHeight = compact ? 1.95 : 2.05;
    final liBottom = compact ? 12.0 : 13.6;

    return _NarrowInfoScaffold(
      iconSvg: AsbIcons.privacyShield,
      title: 'حریم خصوصی',
      children: [
        SizedBox(height: contentTop),
        for (var s = 0; s < _privacySections.length; s++) ...[
          Padding(
            padding: EdgeInsets.only(
              bottom: s == _privacySections.length - 1 ? 0 : sectionBottom,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: EdgeInsets.only(bottom: titleBottom),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      AsbSvgIcon(
                        _privacySections[s].iconSvg,
                        size: iconSize,
                        color: AsbColors.ochre,
                      ),
                      SizedBox(width: titleGap),
                      Expanded(
                        child: Text(
                          _privacySections[s].title,
                          style: TextStyle(
                            fontFamily: AsbFonts.display,
                            fontSize: titleSize,
                            fontWeight: FontWeight.w700,
                            height: 1.7,
                            color: palette.textPrimary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                for (var i = 0; i < _privacySections[s].items.length; i++)
                  Padding(
                    padding: EdgeInsetsDirectional.only(
                      start: compact ? 8 : 10,
                      bottom: i == _privacySections[s].items.length - 1
                          ? 0
                          : liBottom,
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: EdgeInsets.only(
                            top: listSize * listHeight * 0.42,
                            left: 10,
                          ),
                          child: Container(
                            width: 6,
                            height: 6,
                            decoration: const BoxDecoration(
                              color: AsbColors.ochre,
                              shape: BoxShape.circle,
                            ),
                          ),
                        ),
                        Expanded(
                          child: Text(
                            _privacySections[s].items[i],
                            textAlign: TextAlign.justify,
                            style: TextStyle(
                              fontFamily: AsbFonts.primary,
                              fontSize: listSize,
                              height: listHeight,
                              color: palette.textPrimary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

const _termsSections = <_PrivacySectionData>[
  _PrivacySectionData(
    iconSvg: AsbIcons.mapPin,
    title: '۱. مشخصات ارائه‌دهنده‌ی خدمات (ماده‌ی ۳۳ قانون تجارت الکترونیکی)',
    items: [
      'این وبگاه با نام فارسی «نشر اسب» و نام لاتین «Asb Pub» به صاحب‌امتیازی امیرمحمد شیرازیان، در زمینه‌ی انتشار و عرضه‌ی قانونی آثار دیجیتال ادبی فعالیت می‌کند.',
      'نشانی رسمی: استان قم، شهرستان قم، بخش مرکزی، شهر قنوات، محله‌ی باهنر، کوچه‌ی حاجی‌آباد ۱۸، کوچه‌ی باهنر ۱۳، پلاک ۱۰۰، طبقه‌ی همکف.',
      'کد پستی: ۳۷۳۱۷۵۳۶۶۱',
      'شماره‌ی تماس رسمی: ۰۹۳۰۶۴۷۷۷۴۱',
      'پست الکترونیکی رسمی: asbpub.official@gmail.com',
    ],
  ),
  _PrivacySectionData(
    iconSvg: AsbIcons.bookOpenSimple,
    title: '۲. مشخصات آثار دیجیتال و اطلاعات پیش از خرید (ماده‌ی ۳۳ قانون تجارت الکترونیکی)',
    items: [
      'همه‌ی آثار عرضه‌شده در نشر اسب به صورت دیجیتال و بدون نسخه‌ی چاپی هستند. پس از خرید، فایل مجزایی مانند PDF یا EPUB ارسال نمی‌شود و اثر خریداری‌شده مستقیم در حساب کاربری و کتاب‌خانه‌ی خریدار در دسترس قرار می‌گیرد.',
      'بهای نهایی هر اثر به تومان، پیش از پرداخت در صفحه‌ی معرفی همان اثر به صورت شفاف نمایش داده می‌شود. هیچ هزینه‌ی ارسال، بسته‌بندی یا مبلغ پنهان دیگری به قیمت اعلام‌شده اضافه نمی‌شود.',
      'برای آثار داستانی و کتاب‌های پولی، نمونه‌ی رایگان پیش از خرید در دسترس است تا خریدار بتواند پیش از پرداخت با کیفیت متن و محیط کتاب‌خوان آشنا شود.',
      'زمان تقریبی مطالعه، نام پدیدآورندگان، معرفی کوتاه اثر و شرایط پیش‌فروش (در صورت پیش‌فروش بودن اثر) در صفحه‌ی هر اثر پیش از انجام معامله درج شده‌است.',
    ],
  ),
  _PrivacySectionData(
    iconSvg: AsbIcons.privacyCreditCard,
    title: '۳. پرداخت و تحویل آنی',
    items: [
      'پرداخت از طریق درگاه بانکی اینترنتی عضو شبکه‌ی شتاب انجام می‌شود و بلافاصله پس از تأیید پرداخت، سفارش در حساب کاربری خریدار ثبت می‌شود.',
      'آثار منتشرشده پس از پرداخت موفق به شکل تحویل آنی و خودکار در کتاب‌خانه‌ی کاربر فعال می‌شوند. مطالعه‌ی کتاب‌ها و داستان‌های خریداری‌شده در برنامه‌های بومی نشر اسب (اندروید، ویندوز و مک) و وب‌برنامه‌ی آی‌اواس انجام می‌شود و مقاله‌های مجله‌ی اسب مستقیم روی وبگاه نیز قابل مطالعه‌اند.',
      'در سفارش‌های پیش‌فروش، تاریخ انتشار مورد انتظار پیش از خرید در صفحه‌ی اثر اعلام می‌شود و اثر در زمان انتشار به صورت خودکار به کتاب‌خانه‌ی خریدار افزوده می‌شود.',
    ],
  ),
  _PrivacySectionData(
    iconSvg: AsbIcons.refundRotate,
    title: '۴. حق انصراف، لغو سفارش و بازگشت وجه (ماده‌ی ۳۷ و ۳۸ قانون تجارت الکترونیکی)',
    items: [
      'بر اساس ماده‌ی ۳۷ قانون تجارت الکترونیکی، مصرف‌کننده در معاملات از راه دور اصولاً تا ۷ روز کاری حق انصراف از معامله را دارد.',
      'با توجه به ماده‌ی ۳۸ همین قانون (استثنائات حق انصراف در ارائه‌ی محتوای دیجیتال و خدماتی که تحویل آنی آن‌ها با درخواست خریدار آغاز شده‌است)، برای آثار دیجیتال منتشرشده پس از بررسی نمونه‌ی رایگان و فعال‌سازی آنی دسترسی کامل به متن، امکان انصراف سلیقه‌ای پس از تحویل وجود ندارد.',
      'در موارد زیر، حق لغو سفارش و بازگشت وجه به صورت کامل و بدون کسر کارمزد محفوظ است:',
      'پرداخت ناموفق یا کسر وجه تکراری که پس از تأیید بانکی باعث فعال نشدن اثر در کتاب‌خانه شده باشد.',
      'وجود نقص فنی غیرقابل رفع در ارائه‌ی محتوای خریداری‌شده که مانع دسترسی به اثر شود و از سوی پشتیبانی برطرف نگردد.',
      'درخواست انصراف از سفارش‌های پیش‌فروش پیش از زمان انتشار اثر (در مهلت ۷ روز کاری مطابق ماده‌ی ۳۷) یا تأخیر غیرموجه در انتشار از تاریخ اعلام‌شده.',
      'در همه‌ی موارد واجد شرایط، بازگشت وجه پس از بررسی و تأیید درخواست، حداکثر ظرف ۷۲ ساعت کاری به همان حساب یا کارت بانکی مبدأ انجام می‌شود.',
    ],
  ),
  _PrivacySectionData(
    iconSvg: AsbIcons.privacyCommentGift,
    title: '۵. حساب کاربری و کارت‌های هدیه',
    items: [
      'خرید آثار دیجیتال و نگهداری آن‌ها نیازمند ورود به حساب کاربری معتبر است و مسئولیت حفظ دسترسی به ایمیل و حساب کاربری بر عهده‌ی کاربر است.',
      'کارت‌ها و کدهای هدیه‌ی صادرشده در نشر اسب پس از ثبت و فعال‌سازی در حساب گیرنده به صورت دائمی در کتاب‌خانه‌ی او قرار می‌گیرند و پیش از فعال‌سازی، غیرقابل تعویض با وجه نقد هستند.',
      'نحوه‌ی نگهداری و حفاظت از داده‌های کاربران در صفحه‌ی «حریم خصوصی» به طور کامل شرح داده شده‌است.',
    ],
  ),
  _PrivacySectionData(
    iconSvg: AsbIcons.shieldCheck,
    title: '۶. حقوق مالکیت فکری و استفاده‌ی مجاز',
    items: [
      'حقوق نشر، ترجمه، ویرایش و طراحی همه‌ی آثار منتشرشده در نشر اسب محفوظ است. خرید یک اثر تنها مجوز استفاده‌ی شخصی و غیرتجاری برای همان خریدار است.',
      'هر گونه بازنشر، نسخه‌برداری کامل، فروش مجدد یا اشتراک‌گذاری غیرمجاز متن آثار خریداری‌شده در بیرون از بستر نشر اسب مجاز نیست.',
    ],
  ),
  _PrivacySectionData(
    iconSvg: AsbIcons.contactHeadset,
    title: '۷. پشتیبانی، پیگیری و ثبت شکایات',
    items: [
      'برای پیگیری سفارش‌ها، درخواست بازگشت وجه یا ثبت شکایت می‌توانید از صفحه‌ی «ارتباط با ما»، پیام‌گیر تلگرام (@asb_pub_contact)، ایمیل asbpub.official@gmail.com یا شماره‌ی تماس ۰۹۳۰۶۴۷۷۷۴۱ استفاده کنید.',
      'ساعات پاسخ‌گویی پشتیبانی همه‌روزه از ساعت ۹ تا ۲۱ است و همه‌ی پیام‌ها و شکایات ثبت‌شده حداکثر ظرف ۲۴ ساعت کاری بررسی و پاسخ داده می‌شوند.',
    ],
  ),
];

class _TermsPage extends StatelessWidget {
  const _TermsPage();

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    final compact = MediaQuery.sizeOf(context).width <= 600;
    final contentTop = compact ? 4.0 : 6.0;
    final sectionBottom = compact ? 32.0 : 42.0;
    final titleGap = compact ? 8.0 : 10.0;
    final titleBottom = compact ? 14.0 : 18.0;
    final titleSize = compact ? 16.8 : 18.88;
    final iconSize = compact ? 22.0 : 26.0;
    final listSize = compact ? 16.0 : 16.96;
    final listHeight = compact ? 1.95 : 2.05;
    final liBottom = compact ? 12.0 : 13.6;

    return _NarrowInfoScaffold(
      iconSvg: AsbIcons.termsDocument,
      title: 'قوانین و مقررات',
      children: [
        SizedBox(height: contentTop),
        for (var s = 0; s < _termsSections.length; s++) ...[
          Padding(
            padding: EdgeInsets.only(
              bottom: s == _termsSections.length - 1 ? 0 : sectionBottom,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: EdgeInsets.only(bottom: titleBottom),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      AsbSvgIcon(
                        _termsSections[s].iconSvg,
                        size: iconSize,
                        color: AsbColors.ochre,
                      ),
                      SizedBox(width: titleGap),
                      Expanded(
                        child: Text(
                          _termsSections[s].title,
                          style: TextStyle(
                            fontFamily: AsbFonts.display,
                            fontSize: titleSize,
                            fontWeight: FontWeight.w700,
                            height: 1.7,
                            color: palette.textPrimary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                for (var i = 0; i < _termsSections[s].items.length; i++)
                  Padding(
                    padding: EdgeInsetsDirectional.only(
                      start: compact ? 8 : 10,
                      bottom: i == _termsSections[s].items.length - 1
                          ? 0
                          : liBottom,
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: EdgeInsets.only(
                            top: listSize * listHeight * 0.42,
                            left: 10,
                          ),
                          child: Container(
                            width: 6,
                            height: 6,
                            decoration: const BoxDecoration(
                              color: AsbColors.ochre,
                              shape: BoxShape.circle,
                            ),
                          ),
                        ),
                        Expanded(
                          child: Text(
                            _termsSections[s].items[i],
                            textAlign: TextAlign.justify,
                            style: TextStyle(
                              fontFamily: AsbFonts.primary,
                              fontSize: listSize,
                              height: listHeight,
                              color: palette.textPrimary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _AboutPage extends StatelessWidget {
  const _AboutPage();

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    const highlightStyle = TextStyle(
      fontWeight: FontWeight.w700,
      color: AsbColors.ochre,
    );

    return _NarrowInfoScaffold(
      iconSvg: AsbIcons.aboutCake,
      title: 'من رؤیایی دارم',
      children: [
        const _ProseParagraph(
          text:
              'همیشه دلم می‌خواست نشر خودم را داشته باشم و کتاب‌هایی را منتشر کنم که دوستشان دارم؛ با همان کیفیتی که فکر می‌کنم لایق خواننده‌ها و کتاب‌هاست.',
        ),
        const _ProseParagraph(
          text:
              'سال‌ها با این رؤیا زندگی کردم تا شاید روزی شرایط فراهم شود، اما مگر در این جغرافیای همیشه‌متلاطم روز خوب از راه می‌رسد؟ این شد که در دل سیاه‌ترین روزها که هزار بلا و مصیبت بر سرمان ریخته بود و در ناامیدی دست‌وپا می‌زدم دیدم دیگر جای صبر نیست. با خودم گفتم: «مگر عمر ما چه‌قدر است که دست‌به‌کار نشوم؟»',
        ),
        const _ProseParagraph(
          spans: [
            TextSpan(text: 'نشر اسب', style: highlightStyle),
            TextSpan(
              text:
                  ' این‌گونه زاده شد؛ برای انتشار داستان‌هایی گُلچین‌شده که دقیق و با حوصله ترجمه و ویرایش می‌شوند تا به زیباترین شکل ممکن به دست شما برسند و از خواندنشان لذت ببرید. این تازه آغاز راه است؛ فعلاً داستان‌ها به صورت آنلاین منتشر می‌شوند.',
            ),
          ],
        ),
        const _ProseParagraph(
          spans: [
            TextSpan(text: 'به خودم و خوانندگانی که '),
            TextSpan(text: 'نشر اسب', style: highlightStyle),
            TextSpan(
              text:
                  ' را انتخاب می‌کنند قول می‌دهم بهترین داستان‌ها را با بالاترین کیفیتی که در توانم است منتشر کنم. بسیار خوش‌حال می‌شوم در این مسیر همراهم باشید؛ داستان‌هایمان را بخوانید و اگر دوستشان داشتید، به دوستانتان معرفی کنید.',
            ),
          ],
          bottomMargin: 0,
        ),
        const SizedBox(height: 50),
        Align(
          alignment: AlignmentDirectional.centerEnd,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'امیرمحمد شیرازیان',
                style: TextStyle(
                  fontFamily: AsbFonts.primary,
                  fontSize: 17.6,
                  fontWeight: FontWeight.w700,
                  color: palette.textPrimary,
                ),
              ),
              const SizedBox(height: 5),
              const Text(
                '۱۰ تیرماه ۱۴۰۵',
                style: TextStyle(
                  fontFamily: AsbFonts.primary,
                  fontSize: 15.2,
                  color: AsbColors.danger,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _SupportInfoPage extends StatefulWidget {
  const _SupportInfoPage();

  @override
  State<_SupportInfoPage> createState() => _SupportInfoPageState();
}

class _SupportInfoPageState extends State<_SupportInfoPage> {
  static const _darametUrl = 'https://daramet.com/asbpub';
  static const _usdtAddress = '0xda3602315A5d363d41B646913Af5D193128171B7';
  static const _trustWalletUrl =
      'https://link.trustwallet.com/send?coin=20000714&address=0xda3602315A5d363d41B646913Af5D193128171B7&token_id=0x55d398326f99059fF775485246999027B3197955';

  bool _copyBusy = false;
  bool _copied = false;
  bool _copyFailed = false;
  bool _darametHovered = false;
  Timer? _copyResetTimer;

  @override
  void dispose() {
    _copyResetTimer?.cancel();
    super.dispose();
  }

  Future<void> _copyUsdtAddress() async {
    if (_copyBusy) return;
    _copyBusy = true;
    var ok = true;
    try {
      await Clipboard.setData(const ClipboardData(text: _usdtAddress));
    } catch (_) {
      ok = false;
    }
    if (!mounted) return;
    setState(() {
      _copied = ok;
      _copyFailed = !ok;
    });
    _copyResetTimer?.cancel();
    _copyResetTimer = Timer(const Duration(seconds: 2), () {
      _copyBusy = false;
      if (mounted) {
        setState(() {
          _copied = false;
          _copyFailed = false;
        });
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    final compact = MediaQuery.sizeOf(context).width <= 600;
    final qrSize = compact ? 168.0 : 150.0;
    const highlightStyle = TextStyle(
      fontWeight: FontWeight.w700,
      color: AsbColors.ochre,
    );

    final copyLabel = _copied
        ? 'برداشته شد'
        : (_copyFailed ? 'برداشته نشد' : 'برداشتن نشانی');

    final darametCard = MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _darametHovered = true),
      onExit: (_) => setState(() => _darametHovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => launchUrl(
          Uri.parse(_darametUrl),
          mode: LaunchMode.externalApplication,
        ),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 24),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AsbSpacing.radiusMd),
            border: Border.all(
              color: _darametHovered
                  ? AsbColors.ochre
                  : AsbColors.ochre.withValues(alpha: 0.45),
            ),
            boxShadow: _darametHovered
                ? [
                    BoxShadow(
                      color: AsbColors.ochre.withValues(alpha: 0.16),
                      blurRadius: 26,
                      offset: const Offset(0, 10),
                    ),
                  ]
                : null,
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                AsbColors.ochre.withValues(alpha: 0.07),
                AsbColors.ochre.withValues(alpha: 0.02),
              ],
            ),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.start,
            children: [
              _SupportQrBox(
                assetPath: 'assets/images/donate_daramet.svg',
                size: qrSize,
              ),
              const SizedBox(height: 18),
              Text(
                'حمایت ریالی',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: AsbFonts.primary,
                  fontSize: 18.4,
                  fontWeight: FontWeight.w700,
                  color: palette.textPrimary,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'از راه دارمت، با کارت بانکی ایرانی',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: AsbFonts.primary,
                  fontSize: 14.08,
                  color: palette.textSecondary,
                ),
              ),
              const SizedBox(height: 16),
              AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                padding: const EdgeInsets.symmetric(
                  horizontal: 26,
                  vertical: 11,
                ),
                decoration: BoxDecoration(
                  color: _darametHovered
                      ? AsbColors.ochreHover
                      : AsbColors.ochre,
                  borderRadius: BorderRadius.circular(AsbSpacing.radiusMd),
                ),
                child: const Text(
                  'حمایت از راه دارمت',
                  style: TextStyle(
                    fontFamily: AsbFonts.primary,
                    fontSize: 14.72,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );

    final usdtCard = Container(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 24),
      decoration: BoxDecoration(
        color: palette.body,
        border: Border.all(color: palette.border),
        borderRadius: BorderRadius.circular(AsbSpacing.radiusMd),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.start,
        children: [
          _SupportQrBox(
            assetPath: 'assets/images/donate_usdt.svg',
            size: qrSize,
          ),
          const SizedBox(height: 18),
          Text(
            'حمایت با تتر (USDT)',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: AsbFonts.primary,
              fontSize: 16.32,
              fontWeight: FontWeight.w700,
              color: palette.textPrimary,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'شبکه‌ی BEP20',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: AsbFonts.primary,
              fontSize: 14.08,
              color: palette.textSecondary,
            ),
          ),
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: palette.surface,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: palette.border),
            ),
            child: SelectableText(
              _usdtAddress,
              textDirection: TextDirection.ltr,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: 'monospace',
                fontSize: 11.52,
                color: palette.textSecondary,
              ),
            ),
          ),
          const SizedBox(height: 14),
          OutlinedButton(
            onPressed: _copyUsdtAddress,
            style: OutlinedButton.styleFrom(
              backgroundColor: _copied ? AsbColors.ochre : Colors.transparent,
              foregroundColor: _copied ? Colors.white : palette.textPrimary,
              side: BorderSide(
                color: _copied ? AsbColors.ochre : palette.border,
              ),
              padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 11),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AsbSpacing.radiusMd),
              ),
            ),
            child: Text(
              copyLabel,
              style: const TextStyle(
                fontFamily: AsbFonts.ui,
                fontSize: 14.4,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(height: 8),
          TextButton(
            onPressed: () => launchUrl(
              Uri.parse(_trustWalletUrl),
              mode: LaunchMode.externalApplication,
            ),
            style: TextButton.styleFrom(
              foregroundColor: palette.textSecondary,
              minimumSize: Size.zero,
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: const Text(
              'گشودن در تراست‌ولت',
              style: TextStyle(
                fontFamily: AsbFonts.primary,
                fontSize: 13.12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );

    return _NarrowInfoScaffold(
      iconSvg: AsbIcons.heart,
      title: 'حمایت از نشر اسب',
      children: [
        const _ProseParagraph(
          text:
              'هر نوشته‌ای که این‌جا می‌خوانید راهی طولانی را پشت‌سر گذاشته‌است: از انتخاب میان ده‌ها اثر تا متنی که سطربه‌سطر سنجیده و بارها ویرایش شده و جلدی که اختصاصاً برای همان اثر طراحی شده‌است.',
        ),
        const _ProseParagraph(
          text:
              'نشر اسب هیچ حامی مالی یا سرمایه‌گذاری ندارد؛ دارایی ما وقت و دل‌بستگی چند نفر است و البته خوانندگانی که برای ادبیات مستقل ارزش قائل‌اند.',
        ),
        const _ProseParagraph(
          spans: [
            TextSpan(text: 'اگر از خواندن در '),
            TextSpan(text: 'نشر اسب', style: highlightStyle),
            TextSpan(
              text:
                  ' بهره‌ای برده‌اید، حمایت شما انتشار اثر بعدی را ممکن می‌سازد.',
            ),
          ],
          bottomMargin: 0,
        ),
        const SizedBox(height: 22),
        LayoutBuilder(
          builder: (context, constraints) {
            if (constraints.maxWidth >= 600) {
              return IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(child: darametCard),
                    const SizedBox(width: 24),
                    Expanded(child: usdtCard),
                  ],
                ),
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                darametCard,
                const SizedBox(height: 24),
                usdtCard,
              ],
            );
          },
        ),
        const SizedBox(height: 32),
        Container(
          padding: const EdgeInsets.only(top: 24),
          decoration: BoxDecoration(
            border: Border(top: BorderSide(color: palette.border)),
          ),
          child: Text(
            'در کنار حمایت مالی، خواندن، به اشتراک گذاشتن و معرفی آثار هم راهی برای همراهی با اسب است.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: AsbFonts.primary,
              fontSize: 14.72,
              height: 2.0,
              color: palette.textSecondary,
            ),
          ),
        ),
      ],
    );
  }
}

class _SupportQrBox extends StatelessWidget {
  const _SupportQrBox({
    required this.assetPath,
    required this.size,
  });

  final String assetPath;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(6),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0D000000),
            blurRadius: 8,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: SvgPicture.asset(
        assetPath,
        fit: BoxFit.contain,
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
  final _accountController = TextEditingController();
  final _subjectController = TextEditingController();
  final _messageController = TextEditingController();

  final _nameFocus = FocusNode();
  final _subjectFocus = FocusNode();
  final _messageFocus = FocusNode();

  bool _busy = false;
  bool _telegramHovered = false;

  @override
  void initState() {
    super.initState();
    for (final node in [_nameFocus, _subjectFocus, _messageFocus]) {
      node.addListener(() {
        if (mounted) setState(() {});
      });
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _accountController.dispose();
    _subjectController.dispose();
    _messageController.dispose();
    _nameFocus.dispose();
    _subjectFocus.dispose();
    _messageFocus.dispose();
    super.dispose();
  }

  void _notify(String message) {
    if (!mounted) return;
    showAsbToast(context, message);
  }

  Future<void> _handleSubmit() async {
    if (_busy) return;
    final checks = <(TextEditingController, FocusNode)>[
      (_nameController, _nameFocus),
      (_subjectController, _subjectFocus),
      (_messageController, _messageFocus),
    ];
    for (final (controller, focusNode) in checks) {
      if (controller.text.trim().isEmpty) {
        _notify('لطفاً این بخش را پُر کنید.');
        focusNode.requestFocus();
        return;
      }
    }

    final supabase = ref.read(supabaseClientProvider);
    var session = supabase?.auth.currentSession;
    if (session == null) {
      final signedIn = await showAsbAuthModal(context);
      if (!mounted) return;
      session = supabase?.auth.currentSession;
      if (!signedIn || session == null) return;
    }

    await _send();
  }

  Future<void> _send() async {
    setState(() => _busy = true);
    try {
      await ref.read(apiClientProvider).postApi(
        '/contact',
        data: {
          'name': _nameController.text.trim(),
          'subject': _subjectController.text.trim(),
          'message': _messageController.text.trim(),
        },
      );
      if (!mounted) return;
      _nameController.clear();
      _subjectController.clear();
      _messageController.clear();
      _notify('ایمیل شما ارسال شد.');
    } on DioException catch (e) {
      if (!mounted) return;
      final response = e.response;
      if (response != null) {
        String? serverError;
        final raw = response.data;
        if (raw is Map && raw['error'] is String) {
          serverError = (raw['error'] as String).trim();
        } else if (raw is String) {
          try {
            final parsed = jsonDecode(raw);
            if (parsed is Map && parsed['error'] is String) {
              serverError = (parsed['error'] as String).trim();
            }
          } catch (_) {}
        }
        _notify(
          serverError != null && serverError.isNotEmpty
              ? serverError
              : 'پیام ارسال نشد.',
        );
      } else {
        _notify('ارتباط با سرور برقرار نشد.');
      }
    } catch (_) {
      if (!mounted) return;
      _notify('پیام ارسال نشد.');
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  InputDecoration _formDecoration(
    AsbPalette palette, {
    required bool focused,
    String? hintText,
    TextDirection? hintTextDirection,
  }) {
    return InputDecoration(
      hintText: hintText,
      hintTextDirection: hintTextDirection,
      hintStyle: TextStyle(
        fontFamily: AsbFonts.primary,
        fontSize: 14.4,
        color: palette.textSecondary.withValues(alpha: 0.72),
      ),
      counterText: '',
      filled: true,
      fillColor: palette.body,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AsbSpacing.radiusMd),
        borderSide: BorderSide(color: palette.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AsbSpacing.radiusMd),
        borderSide: BorderSide(color: palette.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AsbSpacing.radiusMd),
        borderSide: const BorderSide(color: AsbColors.ochre),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    final email = ref.watch(authProvider).user?.email ?? '';
    if (_accountController.text != email) {
      _accountController.text = email;
    }

    final sectionTitleStyle = TextStyle(
      fontFamily: AsbFonts.display,
      fontSize: 18.4,
      fontWeight: FontWeight.w700,
      color: palette.textPrimary,
    );
    final labelStyle = TextStyle(
      fontFamily: AsbFonts.primary,
      fontSize: 15.2,
      fontWeight: FontWeight.w700,
      color: palette.textPrimary,
    );
    final inputStyle = TextStyle(
      fontFamily: AsbFonts.primary,
      fontSize: 14.4,
      color: palette.textPrimary,
    );

    return _NarrowInfoScaffold(
      iconSvg: AsbIcons.contactHeadset,
      title: 'ارتباط با ما',
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const AsbSvgIcon(
                  AsbIcons.telegram,
                  size: 20,
                  color: AsbColors.ochre,
                ),
                const SizedBox(width: 8),
                Text('پاسخ‌گویی سریع در تلگرام', style: sectionTitleStyle),
              ],
            ),
            const SizedBox(height: 19.2),
            Text(
              'برای دریافت پاسخ سریع‌تر، به تلگرام نشر اسب پیام بدهید.',
              style: TextStyle(
                fontFamily: AsbFonts.primary,
                fontSize: 15.68,
                height: 1.9,
                color: palette.textSecondary,
              ),
            ),
            const SizedBox(height: 24),
            MouseRegion(
              cursor: SystemMouseCursors.click,
              onEnter: (_) => setState(() => _telegramHovered = true),
              onExit: (_) => setState(() => _telegramHovered = false),
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => launchUrl(
                  Uri.parse(_telegramContactUrl),
                  mode: LaunchMode.externalApplication,
                ),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(vertical: 13.6),
                  decoration: BoxDecoration(
                    color: _telegramHovered
                        ? AsbColors.ochre.withValues(alpha: 0.10)
                        : Colors.transparent,
                    border: Border.all(color: AsbColors.ochre),
                    borderRadius: BorderRadius.circular(AsbSpacing.radiusMd),
                  ),
                  alignment: Alignment.center,
                  child: const Text(
                    'ورود به تلگرام',
                    style: TextStyle(
                      fontFamily: AsbFonts.primary,
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: AsbColors.ochre,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 44),
        Container(height: 1, color: palette.border),
        const SizedBox(height: 36),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const AsbSvgIcon(
                  AsbIcons.contactMail,
                  size: 20,
                  color: AsbColors.ochre,
                ),
                const SizedBox(width: 8),
                Text('ارسال ایمیل', style: sectionTitleStyle),
              ],
            ),
            const SizedBox(height: 19.2),
            Text('نام و نام خانوادگی', style: labelStyle),
            const SizedBox(height: 8),
            TextField(
              controller: _nameController,
              contextMenuBuilder: buildAsbTextContextMenu,
              focusNode: _nameFocus,
              maxLength: 100,
              textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.name],
              style: inputStyle,
              decoration:
                  _formDecoration(palette, focused: _nameFocus.hasFocus),
            ),
            const SizedBox(height: 24),
            Text('نشانی ایمیل', style: labelStyle),
            const SizedBox(height: 8),
            Focus(
              canRequestFocus: false,
              descendantsAreFocusable: false,
              child: TextField(
                controller: _accountController,
                contextMenuBuilder: buildAsbTextContextMenu,
                readOnly: true,
                textDirection:
                    email.isEmpty ? TextDirection.rtl : TextDirection.ltr,
                textAlign: email.isEmpty ? TextAlign.right : TextAlign.left,
                style: inputStyle,
                decoration: _formDecoration(
                  palette,
                  focused: false,
                  hintText: 'این بخش پس از ورود | ثبت‌نام خودکار پُر می‌شود.',
                  hintTextDirection:
                      email.isEmpty ? TextDirection.rtl : TextDirection.ltr,
                ),
              ),
            ),
            const SizedBox(height: 24),
            Text('موضوع پیام', style: labelStyle),
            const SizedBox(height: 8),
            TextField(
              controller: _subjectController,
              contextMenuBuilder: buildAsbTextContextMenu,
              focusNode: _subjectFocus,
              maxLength: 200,
              textInputAction: TextInputAction.next,
              style: inputStyle,
              decoration:
                  _formDecoration(palette, focused: _subjectFocus.hasFocus),
            ),
            const SizedBox(height: 24),
            Text('متن پیام', style: labelStyle),
            const SizedBox(height: 8),
            TextField(
              controller: _messageController,
              contextMenuBuilder: buildAsbTextContextMenu,
              focusNode: _messageFocus,
              maxLength: 4000,
              minLines: 6,
              maxLines: 10,
              style: inputStyle,
              decoration:
                  _formDecoration(palette, focused: _messageFocus.hasFocus),
            ),
            const SizedBox(height: 24),
            Opacity(
              opacity: _busy ? 0.6 : 1.0,
              child: Material(
                color: _busy ? palette.textSecondary : AsbColors.ochre,
                borderRadius: BorderRadius.circular(AsbSpacing.radiusMd),
                child: InkWell(
                  mouseCursor: _busy ? SystemMouseCursors.basic : SystemMouseCursors.click,
                  borderRadius: BorderRadius.circular(AsbSpacing.radiusMd),
                  onTap: _busy ? null : _handleSubmit,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 13.6),
                    child: Center(
                      child: Text(
                        _busy ? 'در حال ارسال…' : 'ارسال ایمیل',
                        style: TextStyle(
                          fontFamily: AsbFonts.primary,
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: _busy ? palette.body : Colors.white,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 44),
        Container(height: 1, color: palette.border),
        const SizedBox(height: 36),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const AsbSvgIcon(
                  AsbIcons.mapPin,
                  size: 20,
                  color: AsbColors.ochre,
                ),
                const SizedBox(width: 8),
                Text('اطلاعات تماس رسمی', style: sectionTitleStyle),
              ],
            ),
            const SizedBox(height: 18),
            _OfficialContactRow(
              label: 'صاحب امتیاز',
              value: 'امیرمحمد شیرازیان (نشر اسب)',
            ),
            _OfficialContactRow(
              label: 'شماره‌ی تماس',
              value: '۰۹۳۰۶۴۷۷۷۴۱',
              isLtr: true,
              onTap: () => launchUrl(
                Uri.parse('tel:+989306477741'),
                mode: LaunchMode.externalApplication,
              ),
            ),
            _OfficialContactRow(
              label: 'پست الکترونیکی',
              value: 'asbpub.official@gmail.com',
              isLtr: true,
              onTap: () => launchUrl(
                Uri.parse('mailto:asbpub.official@gmail.com'),
                mode: LaunchMode.externalApplication,
              ),
            ),
            const _OfficialContactRow(
              label: 'کد پستی',
              value: '۳۷۳۱۷۵۳۶۶۱',
              isLtr: true,
            ),
            const _OfficialContactRow(
              label: 'نشانی',
              value:
                  'استان قم، شهرستان قم، بخش مرکزی، شهر قنوات، محله‌ی باهنر، کوچه‌ی حاجی‌آباد ۱۸، کوچه‌ی باهنر ۱۳، پلاک ۱۰۰، طبقه‌ی همکف',
            ),
            const _OfficialContactRow(
              label: 'ساعات پاسخ‌گویی',
              value: 'همه‌روزه از ساعت ۹ تا ۲۱',
              showDivider: false,
            ),
          ],
        ),
      ],
    );
  }
}

class _OfficialContactRow extends StatelessWidget {
  const _OfficialContactRow({
    required this.label,
    required this.value,
    this.isLtr = false,
    this.onTap,
    this.showDivider = true,
  });

  final String label;
  final String value;
  final bool isLtr;
  final VoidCallback? onTap;
  final bool showDivider;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    final valueWidget = Text(
      value,
      textDirection: isLtr ? TextDirection.ltr : TextDirection.rtl,
      style: TextStyle(
        fontFamily: AsbFonts.primary,
        fontSize: 14.4,
        height: 1.8,
        fontWeight: onTap != null ? FontWeight.w600 : FontWeight.w400,
        color: onTap != null ? AsbColors.ochre : palette.textPrimary,
      ),
    );
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 11),
      decoration: showDivider
          ? BoxDecoration(
              border: Border(bottom: BorderSide(color: palette.border)),
            )
          : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              fontFamily: AsbFonts.primary,
              fontSize: 12.6,
              fontWeight: FontWeight.w700,
              color: palette.textSecondary,
            ),
          ),
          const SizedBox(height: 4),
          if (onTap != null)
            MouseRegion(
              cursor: SystemMouseCursors.click,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: onTap,
                child: valueWidget,
              ),
            )
          else
            valueWidget,
        ],
      ),
    );
  }
}
