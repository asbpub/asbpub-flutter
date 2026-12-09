import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/config/app_config.dart';
import '../../core/providers/core_providers.dart';
import '../../core/theme/asb_tokens.dart';
import '../../shared/widgets/asb_editorial_widgets.dart';
import '../../shared/widgets/asb_icons.dart';
import '../auth/auth_modal.dart';
import '../auth/auth_provider.dart';

enum AsbInfoPageKind { about, collab, support, privacy }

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
    final compact = MediaQuery.sizeOf(context).width <= 600;
    final bottomPad =
        AsbSpacing.bottomNavHeight + 32 + MediaQuery.paddingOf(context).bottom;
    return Scaffold(
      appBar: const AsbWordmarkHeader(showBack: true),
      body: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          compact ? 16 : 20,
          compact ? 24 : 40,
          compact ? 16 : 20,
          bottomPad,
        ),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _AsbPageHeader(iconSvg: iconSvg, title: title),
                ...children,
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
              'تک‌داستان‌های برق‌آسا، داستان‌های کوتاه، ناداستان‌ها و مطالب مجله در صورت تمایل پدیدآورنده و با هدف دسترسی آزاد مخاطبان، به‌صورت رایگان در وبگاه منتشر می‌شوند. برای آثار بخش رایگان حق‌التألیف یا حق‌الترجمه‌ای پرداخت نمی‌شود و ارسال اثر برای این بخش به‌معنای پذیرش این شرط است.',
            ),
            (
              'آثار الکترونیکی فروشی: ',
              'رمان‌ها، داستان‌های بلند، مجموعه‌داستان‌های کوتاه و برق‌آسا، مجموعه‌ناداستان‌ها و تمامی آثار کوتاه یا مستقلی که پدیدآورنده‌شان انتشار رایگان را انتخاب نکرده باشد، به‌صورت کتاب الکترونیکی و با توافق مالی میان نشر و پدیدآورنده عرضه می‌شوند.',
            ),
            (
              'نسخه‌ی چاپی: ',
              'برای رمان و مجموعه‌ها امکان انتشار نسخه‌ی چاپی به‌صورت چاپ برحسب تقاضا (Print on Demand) نیز وجود خواهد داشت که شرایط آن در مراحل بعدی هماهنگ می‌شود.',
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
              'لطفاً اثر خود را در قالب فایل Word ارسال کنید. متن ارسالی باید یک‌پارچه باشد و در صفحه‌ی نخست آن موارد زیر به‌روشنی درج شوند:',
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
              'برای آثاری که پس از ارزیابی نهایی برای انتشار پذیرفته شوند قرارداد رسمی و مجزایی تنظیم خواهد شد. در این قرارداد جزئیات مربوط به حقوق و تعهدات طرفین، شیوه‌ی انتشار اثر و در صورت انتشار آثار فروشی نحوه‌ی همکاری و حقوق مادی، به‌صورت شفاف مشخص خواهد شد. ارسال اثر برای بررسی به‌منزله‌ی واگذاری حقوق مادی یا معنوی آن به نشر اسب نیست و تمامی حقوق اثر تا زمان امضای قرارداد نزد پدیدآورنده محفوظ خواهد بود.',
          bottomMargin: 0,
        ),
        Container(
          margin: const EdgeInsets.only(top: 56),
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 40),
          decoration: BoxDecoration(
            color: palette.surface,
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
      'برای شمارش بازدیدها و تعداد مطالعه‌ی آثار، نشانی IP و یک شناسه‌ی تصادفی دستگاه ثبت می‌شوند (مشخصات مرورگر نیز تنها به‌صورت لحظه‌ای برای تشخیص ربات‌ها بررسی می‌شود و ذخیره نمی‌شود).',
    ],
  ),
  _PrivacySectionData(
    iconSvg: AsbIcons.privacyHelpCircle,
    title: '۲. چرا این اطلاعات را نگه می‌داریم',
    items: [
      'داده‌های کتابخانه برای نمایش قفسه‌ها، ثبت محل ادامه‌ی مطالعه و همگام‌سازی اطلاعات میان دستگاه‌های شما به کار می‌روند.',
      'اطلاعات سفارش‌ها برای پیگیری پرداخت، فعال‌سازی دسترسی به آثار خریداری‌شده و امور حسابداری نگه‌داری می‌شوند.',
      'دیدگاه‌ها برای نمایش در بخش گفت‌وگوها و فراهم شدن امکان پاسخ‌گویی پدیدآورندگان ثبت می‌شوند.',
      'نشانی ایمیل و شماره‌ی همراه برای احراز هویت امن (ارسال کد تأیید ورود)، بازیابی حساب کاربری، اطلاع‌رسانی‌های ضروری و خبرنامه استفاده می‌شوند.',
    ],
  ),
  _PrivacySectionData(
    iconSvg: AsbIcons.privacyUsersAccess,
    title: '۳. چه کسانی به این اطلاعات دسترسی دارند',
    items: [
      'اطلاعات حساب‌های کاربری و کتابخانه‌ی شما نزد سرویس‌دهندگان فنی وبگاه (پایگاه داده و کلادفلر) نگه‌داری می‌شوند و جز برای کارکردهای خود وبگاه (مانند ارسال اطلاعات به تلگرام نشر یا ارسال دیدگاه برای پدیدآورنده)، در اختیار شخص یا مجموعه‌ی دیگری قرار نمی‌گیرند.',
      'برای ارسال کدهای تأیید ورود و احراز هویت پیامکی، از زیرساخت ارتباطی سامانه‌ی پیامکی (sms.ir) استفاده می‌شود و شماره‌ی همراه شما صرفاً برای ارسال پیامک کد تأیید در اختیار این سامانه قرار می‌گیرد.',
      'وبگاه برای نمایش درست محتوا و اعتبارسنجی قانونی، از زیرساخت‌های استاندارد وب و سامانه‌ی «ای‌نماد» استفاده می‌کند.',
      'اعلان‌های مرورگر از طریق سرویس گوگل فرستاده می‌شوند؛ هم‌چنین پیام‌های ثبت‌نام (به‌همراه نام، نشانی ایمیل یا شماره‌ی همراه)، رسیدهای پرداخت، تأیید کارت هدیه و فرم ارتباط با ما (به‌همراه نام و ایمیل) و دیدگاه‌ها (به‌همراه نام، متن و نسخه‌ی درهم‌شده‌ی نشانی IP) به تلگرام نشر می‌روند و هر دیدگاه پس از تأیید، با نام نویسنده‌ی دیدگاه و متن آن برای پدیدآورنده‌ی همان اثر نیز ارسال می‌شود.',
      'تأیید پرداخت کارت‌به‌کارت و پی‌پال از طریق ربات تلگرام نشر اسب انجام می‌گیرد.',
    ],
  ),
  _PrivacySectionData(
    iconSvg: AsbIcons.privacyClock,
    title: '۴. این اطلاعات را چه مدت نگه می‌داریم',
    items: [
      'اطلاعات حساب کاربری و کتابخانه تا زمانی که حسابتان را حذف نکنید باقی می‌مانند.',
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
      'هر دیدگاه به‌همراه نام ثبت‌شده و متن آن در بخش دیدگاه‌های وبگاه ذخیره می‌شود. اگر می‌خواهید دیدگاه‌ها و پاسخ‌های زیر آن‌ها هم پاک شوند، پیش از حذف حساب کاربری و در همان مرورگری که دیدگاه را با آن نوشته‌اید (چون کد حذف در همان مرورگر ذخیره می‌شود)، دکمه‌ی «حذف» را در زیر همان دیدگاه‌ها بزنید.',
      'اطلاعات کارت هدیه شامل نام فرستنده و گیرنده و ایمیل گیرنده (در صورت ثبت شدن) نگه‌داری می‌شوند، اما با حذف حساب کاربری، ارتباط این کارت‌ها با حساب شما قطع می‌شود.',
      'اطلاعات کارت هدیه (نام و ایمیل یا شماره‌ی گیرنده) تا ۳۰ روز پس از صدور کارت نگه‌داری و پس از آن حذف می‌شود.',
    ],
  ),
  _PrivacySectionData(
    iconSvg: AsbIcons.privacyTrash,
    title: '۷. حذف حساب کاربری',
    items: [
      'با حذف حساب کاربری، نام، شماره‌ی همراه، نشانی ایمیل و مشخصات فردی، وضعیت مطالعه، نشان‌دارها، برجسته‌ها، یادداشت‌ها، تنظیمات و اعلان‌ها از حساب کاربری و پایگاه داده‌ی فعال وبگاه پاک می‌شوند و دسترسی شما به آثار خریداری‌شده نیز به‌طور برگشت‌ناپذیر قطع می‌شود.',
      'سوابق مالی سفارش‌ها، دیدگاه‌های عمومی، کارت‌های هدیه و تاریخچه‌ی عملیات آن‌ها (مانند نام ویرایش‌کننده یا لغوکننده)، اطلاعات پدیدآورندگان (نام، شناسه‌ی تلگرام و شماره‌ی کارت بانکی)، اشتراک خبرنامه، پیام‌های فرستاده‌شده به تلگرام، نسخه‌های پشتیبان و داده‌های شمارنده‌ی مطالعه‌ی آثار (شامل نشانی IP و شناسه‌ی تصادفی دستگاه) با حذف حساب کاربری پاک نمی‌شوند.',
      'گزارش سیستمی حذف حساب، بدون نام و ایمیل شما نگه‌داری می‌شود؛ گزارش‌های ارسال‌شده (شامل گزارش‌های تغییر نام کاربری) پس از سی روز و گزارش‌هایی که ارسال آن‌ها با خطا مواجه شده باشد پس از نود روز خودکار پاک می‌شوند.',
    ],
  ),
  _PrivacySectionData(
    iconSvg: AsbIcons.privacyPhoneDevice,
    title: '۸. کوکی‌ها و حافظه‌ی محلی',
    items: [
      'مرورگر شما اطلاعات ورود به حساب، تنظیمات مطالعه، کتابخانه، نشان‌دارها و برجسته‌ها را در حافظه‌ی محلی دستگاهتان نگه می‌دارد تا در مراجعه‌های بعدی، تجربه‌ی راحت‌تری داشته باشید.',
      'آثاری که برای مطالعه‌ی آفلاین دریافت می‌کنید در حافظه‌ی مرورگر شما ذخیره می‌شوند تا بدون اتصال به اینترنت هم بتوانید آن‌ها را بخوانید.',
      'با حذف حساب کاربری، حافظه‌ی محلی مرورگر تنها در همان دستگاه فعلی پاک می‌شود و اطلاعات دستگاه‌های دیگرتان از راه دور پاک نخواهد شد؛ بنابراین اگر در دستگاه دیگری هم وارد حسابتان شده باشید، نسخه‌ی آفلاین تا زمان اتصال دوباره به اینترنت در آن باقی می‌ماند.',
    ],
  ),
  _PrivacySectionData(
    iconSvg: AsbIcons.privacyEnvelope,
    title: '۹. تماس با ما',
    items: [
      'اگر درباره‌ی اطلاعات حساب خود پرسشی دارید، می‌توانید از صفحه‌ی «ارتباط با ما» و در صورت وارد نشدن به حساب کاربری، مستقیم از پیام‌گیر تلگرام نشر اسب استفاده کنید.',
      'پیام‌هایی که از طریق فرم ارتباط با ما می‌فرستید، به‌همراه نام، موضوع پیام و نشانی ایمیل حساب کاربری (برای فراهم شدن امکان پاسخ‌گویی) برای بخش پشتیبانی نشر اسب ارسال می‌شوند.',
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
                  ' این‌گونه زاده شد؛ برای انتشار داستان‌هایی گُلچین‌شده که دقیق و با حوصله ترجمه و ویرایش می‌شوند تا به زیباترین شکل ممکن به دست شما برسند و از خواندنشان لذت ببرید. این تازه آغاز راه است؛ فعلاً داستان‌ها به‌صورت آنلاین منتشر می‌شوند.',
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

class _SupportInfoPage extends StatelessWidget {
  const _SupportInfoPage();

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
                  'حمایت از نشر اسب',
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
                    'نشر اسب به‌صورت مستقل و با همراهی خوانندگانش پیش می‌رود. خرید آثار، هدیه دادن کتاب به دوستان و حمایت مالی مستقیم، امکان ادامه‌ی ترجمه، ویراستاری و انتشار آثار تازه را فراهم می‌کند.',
                    style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                          fontFamily: AsbFonts.primary,
                          height: 1.95,
                        ),
                  ),
                ),
                const SizedBox(height: 16),
                OutlinedButton.icon(
                  onPressed: () {
                    final uri = Uri.parse(AppConfig.resolveSiteUrl('/support'));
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
  final _accountController = TextEditingController();
  final _subjectController = TextEditingController();
  final _messageController = TextEditingController();

  final _nameFocus = FocusNode();
  final _subjectFocus = FocusNode();
  final _messageFocus = FocusNode();

  bool _busy = false;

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
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            message,
            style: const TextStyle(fontFamily: AsbFonts.primary),
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );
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
      fillColor: focused ? palette.surface : palette.body,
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
                  AsbIcons.contactTelegramSend,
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
            Material(
              color: Colors.transparent,
              borderRadius: BorderRadius.circular(AsbSpacing.radiusMd),
              child: InkWell(
                borderRadius: BorderRadius.circular(AsbSpacing.radiusMd),
                onTap: () => launchUrl(
                  Uri.parse(_telegramContactUrl),
                  mode: LaunchMode.externalApplication,
                ),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(vertical: 13.6),
                  decoration: BoxDecoration(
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
      ],
    );
  }
}
