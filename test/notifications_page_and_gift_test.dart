import 'package:asbpub_app/core/providers/notifications_inbox_provider.dart';
import 'package:asbpub_app/core/services/app_link_handler.dart';
import 'package:asbpub_app/core/services/update_service.dart';
import 'package:asbpub_app/core/theme/asb_theme.dart';
import 'package:asbpub_app/features/auth/auth_provider.dart';
import 'package:asbpub_app/features/gift/gift_card_widget.dart';
import 'package:asbpub_app/features/library/library_service.dart';
import 'package:asbpub_app/features/notifications/notifications_screen.dart';
import 'package:asbpub_app/shared/widgets/asb_editorial_widgets.dart';
import 'package:asbpub_app/shared/widgets/asb_feedback_sheet.dart';
import 'package:asbpub_app/shared/widgets/asb_icons.dart';
import 'package:asbpub_app/shared/widgets/asb_notifications_inbox.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _FakeAuthNotifier extends AuthNotifier {
  _FakeAuthNotifier(this._user);
  final User? _user;

  @override
  AsbAuthState build() => AsbAuthState(user: _user, isLoading: false);
}

class _FakeInboxNotifier extends NotificationsInboxNotifier {
  _FakeInboxNotifier(super.ref, NotificationsInboxState initial) {
    state = initial;
  }

  @override
  Future<void> refresh({bool force = false}) async {}

  @override
  Future<void> markRead(String id) async {
    final next = state.items
        .map((e) => e.id == id ? e.copyWith(read: true) : e)
        .toList(growable: false);
    state = state.copyWith(
      items: next,
      unreadCount: next.where((e) => !e.read).length,
    );
  }

  @override
  Future<void> markAllRead() async {
    final next =
        state.items.map((e) => e.copyWith(read: true)).toList(growable: false);
    state = state.copyWith(items: next, unreadCount: 0);
  }
}

User _makeUser() => User(
      id: 'user-1',
      appMetadata: const {},
      userMetadata: const {'full_name': 'امیرمحمد'},
      aud: 'authenticated',
      createdAt: '2026-12-01T00:00:00Z',
    );

List<AsbInboxNotification> _sampleItems() => const [
      AsbInboxNotification(
        id: 'n-coupon',
        kind: 'coupon',
        title: 'تخفیف زمستانی',
        body: 'کد ویژه برای همه‌ی آثار',
        link: '/latest',
        code: 'ASB30',
        createdAt: '2026-12-25T10:00:00Z',
        read: false,
      ),
      AsbInboxNotification(
        id: 'n-gift-pending',
        kind: 'gift',
        title: 'هدیه‌ای از طرف نشر اسب دارید!',
        body: 'این اثر تقدیم شما.',
        link: '/library?gift=GIFT-AAAA-BBBB',
        code: '',
        giftCode: 'GIFT-AAAA-BBBB',
        giftStatus: 'pending',
        createdAt: '2026-12-24T10:00:00Z',
        read: false,
      ),
      AsbInboxNotification(
        id: 'n-gift-done',
        kind: 'gift',
        title: 'هدیه‌ی پیشین',
        body: 'قبلاً دریافت شده.',
        link: '/library?gift=GIFT-CCCC-DDDD',
        code: '',
        giftCode: 'GIFT-CCCC-DDDD',
        giftStatus: 'redeemed',
        createdAt: '2026-12-23T10:00:00Z',
        read: true,
      ),
      AsbInboxNotification(
        id: 'n-pick',
        kind: 'reading_pick',
        title: 'پیشنهاد ویژه',
        body: 'ویکی‌تاریخ را بخوانید',
        link: '/short-story/desmond-warzel/wikihistory',
        code: '',
        createdAt: '2026-12-22T10:00:00Z',
        read: true,
      ),
      AsbInboxNotification(
        id: 'n-update',
        kind: 'app_update',
        title: 'نسخه‌ی جدید نشر اسب در دسترس است! 🔥',
        body: 'برای به‌روزرسانی لمس کنید.',
        link: 'https://www.asbpub.org/app',
        code: '',
        targetPlatforms: ['android', 'windows', 'macos'],
        createdAt: '2026-12-21T10:00:00Z',
        read: false,
      ),
    ];

void main() {
  test('AsbAppLinkHandler resolves /notifications and /tags and blocks /app externally', () {
    expect(
      AsbAppLinkHandler.resolveUri(Uri.parse('https://www.asbpub.org/notifications'))?.routePath,
      '/notifications',
    );
    expect(
      AsbAppLinkHandler.resolveUri(Uri.parse('https://www.asbpub.org/tags'))?.routePath,
      '/tags',
    );
    final appUri = Uri.parse('https://www.asbpub.org/app');
    expect(AsbAppLinkHandler.resolveUri(appUri), isNull);
    expect(AsbAppLinkHandler.isExternalOnlyUri(appUri), isTrue);
  });

  test('asbNotifKindLabel maps every category accurately', () {
    expect(asbNotifKindLabel('new_works', ''), 'اثر تازه');
    expect(asbNotifKindLabel('reading_pick', ''), 'پیشنهاد مطالعه');
    expect(asbNotifKindLabel('preorder', ''), 'پیش‌خرید');
    expect(asbNotifKindLabel('gift', ''), 'هدیه');
    expect(asbNotifKindLabel('app_update', ''), 'به‌روزرسانی برنامه');
    expect(asbNotifKindLabel('comments', ''), 'پاسخ دیدگاه');
    expect(asbNotifKindLabel('coupon', 'ASB'), 'کد تخفیف');
    expect(asbNotifKindLabel('news', ''), 'اطلاعیه');
  });

  test('asbNotifFullDate formats Jalali Persian date and time cleanly', () {
    final formatted = asbNotifFullDate('2026-12-25T15:10:00Z');
    expect(formatted, contains('دی ۱۴۰۵ ساعت'));
  });

  for (final size in [const Size(390, 844), const Size(1280, 800)]) {
    testWidgets(
      'NotificationsScreen filters, sorts, and displays gift/coupon statuses cleanly at ${size.width.toInt()}x${size.height.toInt()}',
      (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final items = _sampleItems();
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              authProvider.overrideWith(() => _FakeAuthNotifier(_makeUser())),
              notificationsInboxProvider.overrideWith(
                (ref) => _FakeInboxNotifier(
                  ref,
                  NotificationsInboxState(
                    items: items,
                    unreadCount: items.where((e) => !e.read).length,
                    hasLoaded: true,
                  ),
                ),
              ),
            ],
            child: MaterialApp(
              theme: AsbTheme.light(),
              home: const NotificationsScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.text('تخفیف زمستانی'), findsOneWidget);
        expect(find.text('کپی کد'), findsOneWidget);
        expect(find.text('مشاهده و دریافت هدیه'), findsOneWidget);
        expect(find.text('دریافت‌شده'), findsOneWidget);
        expect(
          find.descendant(
            of: find.byType(AsbNotificationCard),
            matching: find.byType(AsbSvgIcon),
          ),
          findsNothing,
        );

        // Filter: تخفیف و هدیه
        await tester.ensureVisible(find.text('تخفیف و هدیه'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('تخفیف و هدیه'));
        await tester.pumpAndSettle();
        expect(find.text('تخفیف زمستانی'), findsOneWidget);
        expect(find.text('هدیه‌ای از طرف نشر اسب دارید!'), findsOneWidget);
        expect(find.text('پیشنهاد ویژه'), findsNothing);

        // Filter: آثار و مطالعه
        await tester.ensureVisible(find.text('آثار و مطالعه'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('آثار و مطالعه'));
        await tester.pumpAndSettle();
        expect(find.text('پیشنهاد ویژه'), findsOneWidget);
        expect(find.text('تخفیف زمستانی'), findsNothing);

        // Filter: اطلاعیه‌ها
        await tester.ensureVisible(find.text('اطلاعیه‌ها'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('اطلاعیه‌ها'));
        await tester.pumpAndSettle();
        expect(find.text('نسخه‌ی جدید نشر اسب در دسترس است! 🔥'), findsOneWidget);

        // Back to all & verify sort order (newest-first, then oldest-first)
        await tester.ensureVisible(find.text('همه'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('همه'));
        await tester.pumpAndSettle();
        final newestFinder = find.text('تخفیف زمستانی');
        final oldestFinder = find.text('نسخه‌ی جدید نشر اسب در دسترس است! 🔥');
        expect(newestFinder, findsOneWidget);
        if (oldestFinder.evaluate().isNotEmpty) {
          expect(
            tester.getTopLeft(newestFinder).dy,
            lessThan(tester.getTopLeft(oldestFinder).dy),
          );
        } else {
          // On short mobile viewports, the oldest item is lazily below the fold.
          await tester.scrollUntilVisible(
            oldestFinder,
            250,
            scrollable: find.byType(Scrollable).first,
          );
          expect(oldestFinder, findsOneWidget);
          await tester.drag(find.byType(CustomScrollView), const Offset(0, 600));
          await tester.pumpAndSettle();
        }

        await tester.tap(find.text('قدیمی‌ترین'));
        await tester.pumpAndSettle();
        expect(oldestFinder, findsOneWidget);
        if (newestFinder.evaluate().isNotEmpty) {
          expect(
            tester.getTopLeft(oldestFinder).dy,
            lessThan(tester.getTopLeft(newestFinder).dy),
          );
        }
        expect(tester.takeException(), isNull);
      },
    );
  }

  for (final size in [const Size(390, 844), const Size(1280, 800)]) {
    testWidgets(
      'NotificationsScreen renders grounded empty-state card and filter reset at ${size.width.toInt()}x${size.height.toInt()}',
      (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              authProvider.overrideWith(() => _FakeAuthNotifier(_makeUser())),
              notificationsInboxProvider.overrideWith(
                (ref) => _FakeInboxNotifier(
                  ref,
                  const NotificationsInboxState(
                    items: [],
                    unreadCount: 0,
                    hasLoaded: true,
                  ),
                ),
              ),
            ],
            child: MaterialApp(
              theme: AsbTheme.light(),
              home: const NotificationsScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.text(kAsbEmptyNotificationsText), findsOneWidget);
        expect(
          find.text('خبرهای تازه، هدیه‌ها، پیشنهادهای مطالعه و کدهای تخفیف شما این‌جا ثبت می‌شوند.'),
          findsOneWidget,
        );

        await tester.pumpWidget(
          ProviderScope(
            key: const ValueKey('filtered'),
            overrides: [
              authProvider.overrideWith(() => _FakeAuthNotifier(_makeUser())),
              notificationsInboxProvider.overrideWith(
                (ref) => _FakeInboxNotifier(
                  ref,
                  NotificationsInboxState(
                    items: [_sampleItems().first],
                    unreadCount: 1,
                    hasLoaded: true,
                  ),
                ),
              ),
            ],
            child: MaterialApp(
              theme: AsbTheme.light(),
              home: const NotificationsScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.ensureVisible(find.text('آثار و مطالعه'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('آثار و مطالعه'));
        await tester.pumpAndSettle();
        expect(find.text('در این دسته اعلانی نیست.'), findsOneWidget);
        expect(find.text('نمایش همه‌ی اعلان‌ها'), findsOneWidget);

        await tester.tap(find.text('نمایش همه‌ی اعلان‌ها'));
        await tester.pumpAndSettle();
        expect(find.text('تخفیف زمستانی'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('showAsbGiftCardPreviewSheet renders member notice and non-member email action while keeping 3 sender buttons', (tester) async {
    const memberGift = LibraryGiftItem(
      code: 'GIFT-1111-2222',
      status: 'pending',
      contentSlug: 'exit-west',
      workTitle: 'خروجی غربی',
      senderName: 'نشر اسب',
      recipientName: 'سارا',
      recipientIsMember: true,
      isSent: true,
      canEdit: true,
    );

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: AsbTheme.light(),
          home: Scaffold(
            body: Builder(
              builder: (ctx) => TextButton(
                onPressed: () => showAsbGiftCardPreviewSheet(
                  ctx,
                  gift: memberGift,
                  readOnly: false,
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(
      find.text('هدیه در حساب گیرنده ثبت شد. می‌توانید کارت هدیه را هم برایش بفرستید.'),
      findsWidgets,
    );
    expect(find.text('فرستادن کارت و متن هدیه'), findsOneWidget);
    expect(find.text('بارگیری تصویر کارت'), findsOneWidget);
    expect(find.text('کپی متن و لینک'), findsOneWidget);

    await tester.tap(find.byTooltip('بستن'));
    await tester.pumpAndSettle();

    const nonMemberGift = LibraryGiftItem(
      code: 'GIFT-3333-4444',
      status: 'pending',
      contentSlug: 'exit-west',
      workTitle: 'خروجی غربی',
      senderName: 'نشر اسب',
      recipientName: 'علی',
      recipientEmail: 'ali@example.com',
      recipientIsMember: false,
      isSent: true,
      canEdit: true,
    );

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: AsbTheme.light(),
          home: Scaffold(
            body: Builder(
              builder: (ctx) => TextButton(
                onPressed: () => showAsbGiftCardPreviewSheet(
                  ctx,
                  gift: nonMemberGift,
                  readOnly: false,
                ),
                child: const Text('open2'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open2'));
    await tester.pumpAndSettle();

    expect(find.text('ارسال ایمیل از دستگاه شما'), findsOneWidget);
    expect(find.text('فرستادن کارت و متن هدیه'), findsOneWidget);
    expect(find.text('بارگیری تصویر کارت'), findsOneWidget);
    expect(find.text('کپی متن و لینک'), findsOneWidget);
  });

  testWidgets(
    'Mobile notification bottom sheet uses root navigator over bottom bar and stays compact while loading',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authProvider.overrideWith(() => _FakeAuthNotifier(_makeUser())),
            notificationsInboxProvider.overrideWith(
              (ref) => _FakeInboxNotifier(
                ref,
                const NotificationsInboxState(
                  items: [],
                  unreadCount: 0,
                  isLoading: true,
                  hasLoaded: false,
                ),
              ),
            ),
          ],
          child: MaterialApp(
            theme: AsbTheme.dark(),
            home: Directionality(
              textDirection: TextDirection.rtl,
              child: Scaffold(
                body: Navigator(
                  onGenerateRoute: (_) => MaterialPageRoute<void>(
                    builder: (_) => const Scaffold(
                      body: Center(
                        child: AsbNotificationBellButton(
                          isDesktop: false,
                          iconColor: Colors.white,
                        ),
                      ),
                    ),
                  ),
                ),
                bottomNavigationBar: const SizedBox(height: 68),
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      await tester.tap(find.byTooltip('اعلان‌ها'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      expect(tester.takeException(), isNull);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.text('اعلان‌ها'), findsOneWidget);
      expect(find.text('مشاهده‌ی همه‌ی اعلان‌ها'), findsOneWidget);

      final panelFinder = find
          .ancestor(
            of: find.text('مشاهده‌ی همه‌ی اعلان‌ها'),
            matching: find.byType(Container),
          )
          .first;
      final panelRect = tester.getRect(panelFinder);
      expect(panelRect.height, lessThan(300));
      expect(panelRect.bottom, greaterThanOrEqualTo(840));
    },
  );

  testWidgets(
    'Mobile AsbWordmarkHeader aligns bell and theme icons symmetrically with no overflow when update exists',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authProvider.overrideWith(() => _FakeAuthNotifier(_makeUser())),
            availableUpdateProvider.overrideWith((_) async => null),
            notificationsInboxProvider.overrideWith(
              (ref) => _FakeInboxNotifier(
                ref,
                const NotificationsInboxState(
                  items: [],
                  unreadCount: 0,
                  hasLoaded: true,
                ),
              ),
            ),
          ],
          child: MaterialApp(
            theme: AsbTheme.dark(),
            home: const Directionality(
              textDirection: TextDirection.rtl,
              child: Scaffold(appBar: AsbWordmarkHeader()),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      final bellCenter = tester.getCenter(find.byTooltip('اعلان‌ها'));
      final themeCenter = tester.getCenter(find.byTooltip('حالت روشن'));
      expect((390.0 - bellCenter.dx) - themeCenter.dx, closeTo(0.0, 1.0));
      expect(themeCenter.dx, closeTo(32.0, 1.0));

      const sampleUpdate = AppUpdateInfo(
        versionCode: 99,
        versionName: '1.1',
        downloadUrl: 'https://dl.asbpub.ir/download/asbpub-1.0.apk',
      );
      await tester.pumpWidget(
        ProviderScope(
          key: const ValueKey('with-update'),
          overrides: [
            authProvider.overrideWith(() => _FakeAuthNotifier(_makeUser())),
            availableUpdateProvider.overrideWith((_) async => sampleUpdate),
            notificationsInboxProvider.overrideWith(
              (ref) => _FakeInboxNotifier(
                ref,
                const NotificationsInboxState(
                  items: [],
                  unreadCount: 0,
                  hasLoaded: true,
                ),
              ),
            ),
          ],
          child: MaterialApp(
            theme: AsbTheme.dark(),
            home: const Directionality(
              textDirection: TextDirection.rtl,
              child: Scaffold(appBar: AsbWordmarkHeader()),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      final bellCenter2 = tester.getCenter(find.byTooltip('اعلان‌ها'));
      final themeCenter2 = tester.getCenter(find.byTooltip('حالت روشن'));
      expect((390.0 - bellCenter2.dx) - themeCenter2.dx, closeTo(0.0, 1.0));
      expect(find.byTooltip('نسخه‌ی جدیدی در دسترس است.'), findsOneWidget);
    },
  );

  for (final size in [const Size(390, 844), const Size(1280, 800)]) {
    testWidgets(
      'AsbNotificationCard pins timestamp far left and handles long text cleanly at ${size.width.toInt()}x${size.height.toInt()}',
      (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        const longTitle =
            'اگر قدرت سفر در زمان را داشتید، نخستین کاری که می‌کردید و نخستین جایی که می‌رفتید دقیقاً چه بود؟';
        const longBody =
            'در «ویکی‌تاریخ» همه می‌روند سراغ کشتن آدولف هیتلر!\n'
            'اما هیچ‌کس نمی‌داند این کار چه زنجیره‌ای از پیامدهای پیش‌بینی‌نشده به راه می‌اندازد.\n'
            'این داستان کوتاه طنز یکی از پُرخواننده‌ترین آثار علمی‌تخیلی نشر اسب است.\n'
            'می‌توانید همین الان رایگان بخوانیدش و دیدگاهتان را بنویسید.\n'
            'پیشنهاد می‌کنیم تا پایان آن را بدون توقف دنبال کنید.\n'
            'خط ششم برای اطمینان از نمایش کامل در صفحه‌ی اعلان‌ها.';
        const timeLabel = '۴ دی ۱۴۰۵ ساعت ۱۸:۴۰';
        const item = AsbInboxNotification(
          id: 'n-long',
          kind: 'reading_pick',
          title: longTitle,
          body: longBody,
          link: '/short-story/desmond-warzel/wikihistory',
          code: '',
          createdAt: '2026-12-25T15:10:00Z',
          read: true,
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: AsbTheme.dark(),
            home: Directionality(
              textDirection: TextDirection.rtl,
              child: Scaffold(
                body: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      AsbNotificationCard(
                        key: const ValueKey('compact-card'),
                        item: item,
                        compact: true,
                        timeText: '۷ دقیقه پیش',
                        onTap: () {},
                        onCopyCode: () {},
                      ),
                      const SizedBox(height: 16),
                      AsbNotificationCard(
                        key: const ValueKey('full-card'),
                        item: item,
                        compact: false,
                        timeText: timeLabel,
                        onTap: () {},
                        onCopyCode: () {},
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);

        final compactRect =
            tester.getRect(find.byKey(const ValueKey('compact-card')));
        final compactTimeRect = tester.getRect(find.text('۷ دقیقه پیش'));
        expect(compactTimeRect.left - compactRect.left, lessThan(36));

        final fullRect =
            tester.getRect(find.byKey(const ValueKey('full-card')));
        final fullTimeRect = tester.getRect(find.text(timeLabel));
        expect(fullTimeRect.left - fullRect.left, lessThan(36));

        final bodyTexts = tester
            .widgetList<Text>(find.text(longBody))
            .toList(growable: false);
        expect(bodyTexts.length, 2);
        expect(bodyTexts[0].maxLines, 3);
        expect(bodyTexts[0].overflow, TextOverflow.ellipsis);
        expect(bodyTexts[1].maxLines, isNull);
      },
    );
  }

  testWidgets(
    'Desktop notifications cards, footer, filters, and sort chips use click mouseCursor',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final items = _sampleItems();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authProvider.overrideWith(() => _FakeAuthNotifier(_makeUser())),
            notificationsInboxProvider.overrideWith(
              (ref) => _FakeInboxNotifier(
                ref,
                NotificationsInboxState(
                  items: items,
                  unreadCount: items.where((e) => !e.read).length,
                  hasLoaded: true,
                ),
              ),
            ),
          ],
          child: MaterialApp(
            theme: AsbTheme.dark(),
            home: const NotificationsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final cardInk = tester.widget<InkWell>(
        find
            .descendant(
              of: find.byType(AsbNotificationCard).first,
              matching: find.byType(InkWell),
            )
            .first,
      );
      expect(cardInk.mouseCursor, SystemMouseCursors.click);

      final copyInk = tester.widget<InkWell>(
        find.ancestor(
          of: find.text('کپی کد'),
          matching: find.byType(InkWell),
        ).first,
      );
      expect(copyInk.mouseCursor, SystemMouseCursors.click);

      final filterInk = tester.widget<InkWell>(
        find.ancestor(
          of: find.text('تخفیف و هدیه'),
          matching: find.byType(InkWell),
        ).first,
      );
      expect(filterInk.mouseCursor, SystemMouseCursors.click);

      final sortInk = tester.widget<InkWell>(
        find.ancestor(
          of: find.text('جدیدترین'),
          matching: find.byType(InkWell),
        ).first,
      );
      expect(sortInk.mouseCursor, SystemMouseCursors.click);
    },
  );

  testWidgets(
    'Gift card preview close button stays unclipped at 40x40 inside header',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      const gift = LibraryGiftItem(
        code: 'GIFT-1234-5678',
        status: 'pending',
        contentSlug: 'dont-look-behind-you',
        workTitle: 'پشت‌سرت را نگاه نکن',
        senderName: 'خودم',
        recipientName: 'امیرمحمد',
        isSent: false,
        canEdit: false,
      );

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: AsbTheme.dark(),
            home: Scaffold(
              body: Builder(
                builder: (ctx) => TextButton(
                  onPressed: () => showAsbGiftCardPreviewSheet(
                    ctx,
                    gift: gift,
                    readOnly: true,
                  ),
                  child: const Text('open-gift'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open-gift'));
      await tester.pumpAndSettle();

      final closeBtnFinder = find.byTooltip('بستن');
      final closeRect = tester.getRect(closeBtnFinder);
      expect(closeRect.height, greaterThanOrEqualTo(40));
      expect(closeRect.width, greaterThanOrEqualTo(40));

      final headerStackRect = tester.getRect(
        find
            .ancestor(of: closeBtnFinder, matching: find.byType(Stack))
            .first,
      );
      expect(closeRect.top, greaterThanOrEqualTo(headerStackRect.top - 0.1));
      expect(closeRect.bottom, lessThanOrEqualTo(headerStackRect.bottom + 0.1));
    },
  );

  testWidgets(
    'AsbFeedbackSheet message field uses muted hintStyle instead of textPrimary',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authProvider.overrideWith(() => _FakeAuthNotifier(_makeUser())),
          ],
          child: MaterialApp(
            theme: AsbTheme.dark(),
            home: Scaffold(
              body: Consumer(
                builder: (ctx, ref, _) => TextButton(
                  onPressed: () => showAsbFeedbackSheet(ctx, ref),
                  child: const Text('open-feedback'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open-feedback'));
      await tester.pumpAndSettle();

      final field = tester.widget<TextField>(find.byType(TextField).first);
      final hintColor = field.decoration?.hintStyle?.color;
      expect(hintColor, isNotNull);
      expect(hintColor, isNot(equals(AsbPalette.dark.textPrimary)));
      expect(hintColor!.a, lessThan(0.9));
    },
  );

  testWidgets(
    'AsbNotificationCard gift pill hugs text width and uses dark-theme green',
    (tester) async {
      const redeemedGift = AsbInboxNotification(
        id: 'n-gift-pill',
        kind: 'gift',
        title: 'نشر اسب',
        body: 'دریا هدیه‌ی شما را دریافت کرد.',
        link: '/library?gift=GIFT-CCCC-DDDD',
        code: '',
        giftCode: 'GIFT-CCCC-DDDD',
        giftStatus: 'redeemed',
        createdAt: '2026-12-23T10:00:00Z',
        read: true,
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AsbTheme.dark(),
          home: Scaffold(
            body: Directionality(
              textDirection: TextDirection.rtl,
              child: SizedBox(
                width: 720,
                child: AsbNotificationCard(
                  item: redeemedGift,
                  onTap: () {},
                  onCopyCode: () {},
                ),
              ),
            ),
          ),
        ),
      );

      final labelFinder = find.text('دریافت‌شده');
      expect(labelFinder, findsOneWidget);

      final pillFinder = find.ancestor(
        of: labelFinder,
        matching: find.byWidgetPredicate((w) {
          if (w is! Container) return false;
          final d = w.decoration;
          return d is BoxDecoration &&
              d.borderRadius == BorderRadius.circular(999);
        }),
      );
      expect(pillFinder, findsOneWidget);
      expect(tester.getSize(pillFinder).width, lessThan(200.0));

      final textWidget = tester.widget<Text>(labelFinder);
      expect(textWidget.style?.color, equals(const Color(0xFF81C784)));
    },
  );
}
