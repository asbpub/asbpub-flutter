import 'package:asbpub_app/core/database/app_database.dart';
import 'package:asbpub_app/core/models/preorder_model.dart';
import 'package:asbpub_app/core/models/work_summary.dart';
import 'package:asbpub_app/core/providers/catalog_providers.dart';
import 'package:asbpub_app/core/services/update_service.dart';
import 'package:asbpub_app/core/theme/asb_theme.dart';
import 'package:asbpub_app/core/theme/asb_tokens.dart';
import 'package:asbpub_app/features/auth/auth_provider.dart';
import 'package:asbpub_app/features/library/library_service.dart';
import 'package:asbpub_app/features/library/library_tab_screen.dart';
import 'package:asbpub_app/features/library/widgets/library_gifts_view.dart';
import 'package:asbpub_app/features/library/widgets/library_offline_view.dart';
import 'package:asbpub_app/features/profile/profile_service.dart';
import 'package:asbpub_app/features/profile/profile_tab_screen.dart';
import 'package:asbpub_app/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _FakeAuthNotifier extends AuthNotifier {
  _FakeAuthNotifier(this._user);
  final User? _user;

  @override
  AsbAuthState build() => AsbAuthState(user: _user);
}

class _FakeLibrarySnapshotNotifier extends LibrarySnapshotNotifier {
  _FakeLibrarySnapshotNotifier(this._snapshot);
  final LibrarySnapshot _snapshot;

  @override
  Future<LibrarySnapshot> build() async => _snapshot;
}

class _FakeEmptyCatalogNotifier extends CatalogNotifier {
  @override
  CatalogState build() => const CatalogState();
}

User _fakeUser({String? email = 'amir@example.com'}) => User(
      id: 'user-123',
      appMetadata: const {},
      userMetadata: const {'full_name': 'امیرمحمد شیرازیان'},
      aud: 'authenticated',
      email: email,
      phone: '+989102549245',
      createdAt: '2026-07-11T10:00:00Z',
    );

LibrarySnapshot _sampleSnapshot() => LibrarySnapshot(
      ownedSlugs: const ['dont-look-behind-you', 'letter-to-a-phoenix'],
      purchasedSlugs: const ['dont-look-behind-you'],
      wantSlugs: const ['exit-west'],
      progressItems: const [
        LibraryProgressItem(
          slug: 'letter-to-a-phoenix',
          percentage: 47,
          updatedAt: '2026-12-09T12:00:00Z',
        ),
        LibraryProgressItem(
          slug: 'dont-look-behind-you',
          percentage: 100,
          isCompleted: true,
          updatedAt: '2026-12-08T12:00:00Z',
        ),
      ],
      highlightsCount: 3,
      notesCount: 2,
      myComments: const [
        {'id': 'c1', 'url': '/short-story/fb/letter-to-a-phoenix', 'text': 'عالی بود', 'status': 'approved'},
      ],
      waitingGifts: const [
        LibraryGiftItem(
          code: 'GIFT-WAIT-0001',
          status: 'pending',
          contentSlug: 'letter-to-a-phoenix',
          workTitle: 'نامه به ققنوس',
          senderName: 'دوست',
          isWaiting: true,
        ),
      ],
      receivedGifts: const [
        LibraryGiftItem(
          code: 'GIFT-RCVD-0002',
          status: 'redeemed',
          contentSlug: 'dont-look-behind-you',
          workTitle: 'پشت‌سرت را نگاه نکن',
          senderName: 'مهسا',
        ),
      ],
      customShelves: const [
        ReadingShelf(id: 's1', name: 'داستان‌های برگزیده', bookSlugs: ['letter-to-a-phoenix']),
      ],
    );

final _sampleBookMap = {
  'letter-to-a-phoenix': const WorkSummary(
    bookId: '1',
    slug: 'letter-to-a-phoenix',
    title: 'نامه به ققنوس',
    author: 'فردریک براون',
    translator: 'حسین شهرابی',
    url: '/short-story/fredric-brown/letter-to-a-phoenix',
    key: '/short-story/fredric-brown/letter-to-a-phoenix',
    cover: '',
    category: 'short-story',
    isPremium: true,
    price: 60000,
    isReaderEnabled: true,
  ),
};

void main() {
  testWidgets('ProfileTabScreen displays Jalali date, real stats, 3 footer rows, and نسخه ۱.۰',
      (tester) async {
    final snapshot = _sampleSnapshot();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authProvider.overrideWith(() => _FakeAuthNotifier(_fakeUser())),
          librarySnapshotProvider
              .overrideWith(() => _FakeLibrarySnapshotNotifier(snapshot)),
          profileOrdersProvider.overrideWith((ref) async => const []),
          profileNewsletterProvider.overrideWith((ref) async => false),
        ],
        child: MaterialApp(
          theme: AsbTheme.light(),
          home: const Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(body: ProfileTabScreen()),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('امیرمحمد شیرازیان'), findsOneWidget);
    expect(find.textContaining('۲۰ تیر ۱۴۰۵'), findsOneWidget);
    expect(find.text('۲'), findsWidgets); // owned count = 2
    expect(find.text('۵'), findsOneWidget); // marks = 3 + 2
    expect(find.text('۱'), findsWidgets); // total gifts & comments
    expect(find.text('حمایت'), findsOneWidget);
    expect(find.text('ارتباط با ما'), findsOneWidget);
    expect(find.text('حریم خصوصی'), findsOneWidget);
    expect(find.textContaining('نسخه‌ی $kCurrentAppVersionLabel'), findsOneWidget);
    expect(find.text('طراح و توسعه‌دهنده: امیرمحمد شیرازیان'), findsOneWidget);
    expect(find.text('خبرنامه'), findsOneWidget);
    expect(find.text('شما عضو خبرنامه نیستید.'), findsOneWidget);
    expect(find.textContaining('(شما عضو خبرنامه'), findsNothing);
  });

  testWidgets('ProfileTabScreen keeps newsletter title for phone-only users without email',
      (tester) async {
    final snapshot = _sampleSnapshot();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authProvider.overrideWith(() => _FakeAuthNotifier(_fakeUser(email: null))),
          librarySnapshotProvider
              .overrideWith(() => _FakeLibrarySnapshotNotifier(snapshot)),
          profileOrdersProvider.overrideWith((ref) async => const []),
          profileNewsletterProvider.overrideWith((ref) async => false),
        ],
        child: MaterialApp(
          theme: AsbTheme.light(),
          home: const Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(body: ProfileTabScreen()),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('خبرنامه'), findsOneWidget);
    expect(
      find.text('برای استفاده از خبرنامه لطفاً در قسمت اطلاعات حساب ایمیل خود را اضافه کنید.'),
      findsOneWidget,
    );
  });

  testWidgets('LibraryTabScreen shows continue reading, 3x2 tiles, and shelves',
      (tester) async {
    final snapshot = _sampleSnapshot();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authProvider.overrideWith(() => _FakeAuthNotifier(_fakeUser())),
          librarySnapshotProvider
              .overrideWith(() => _FakeLibrarySnapshotNotifier(snapshot)),
        ],
        child: MaterialApp(
          theme: AsbTheme.light(),
          home: const Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(body: LibraryTabScreen()),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('کتاب‌خانه‌ی شخصی'), findsOneWidget);
    expect(find.text('در حال مطالعه'), findsOneWidget);
    expect(find.text('۴۷٪'), findsOneWidget);
    expect(find.text('کتاب‌های من'), findsOneWidget);
    expect(find.text('دفترچه'), findsOneWidget);
    expect(find.text('کارنامه'), findsOneWidget);
    expect(find.text('هدیه‌ها'), findsOneWidget);
    expect(find.text('آفلاین'), findsOneWidget);
    expect(find.text('مطالعه‌شده'), findsOneWidget);
    expect(find.text('مطالعه‌شده‌ها'), findsOneWidget);
    expect(find.text('آن‌چه می‌خواهم مطالعه کنم'), findsOneWidget);
    expect(find.text('آثاری که خریده‌ام'), findsOneWidget);
    expect(find.text('داستان‌های برگزیده'), findsOneWidget);

    // Tap "+ قفسه‌ی جدید", verify clean placeholder, then tap "انصراف" without disposal crash
    final newShelfBtn = find.text('+ قفسه‌ی جدید');
    await tester.ensureVisible(newShelfBtn);
    await tester.pumpAndSettle();
    await tester.tap(newShelfBtn);
    await tester.pumpAndSettle();
    expect(find.text('برای قفسه یک عنوان انتخاب کنید.'), findsOneWidget);
    expect(find.textContaining('بهترین داستان‌هایی که خوانده‌ام'), findsNothing);
    expect(find.text('نام قفسه'), findsOneWidget);
    expect(find.text('۰ از ۶۰'), findsOneWidget);
    expect(find.text('0/60'), findsNothing);
    await tester.tap(find.text('انصراف'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('LibraryGiftsView shows مشاهده‌ی کارت before and after redemption',
      (tester) async {
    final snapshot = _sampleSnapshot();
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: AsbTheme.light(),
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(
              body: SingleChildScrollView(
                child: LibraryGiftsView(
                  snapshot: snapshot,
                  bookBySlug: _sampleBookMap,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Waiting gift banner has مشاهده‌ی کارت and received gift row also has مشاهده‌ی کارت
    expect(find.text('مشاهده‌ی کارت'), findsNWidgets(2));
    expect(find.text('دریافت'), findsOneWidget);
  });

  testWidgets('LibraryOfflineView renders empty and populated states',
      (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: AsbTheme.light(),
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(
              body: SingleChildScrollView(
                child: LibraryOfflineView(
                  snapshot: LibrarySnapshot(
                    offlineWorks: [
                      OfflineWork(
                        slug: 'letter-to-a-phoenix',
                        bookId: '1',
                        title: 'نامه به ققنوس',
                        author: 'فردریک براون',
                        translator: 'حسین شهرابی',
                        cover: '',
                        category: 'short-story',
                        isPremium: true,
                        contentHtml: '<p>متن</p>',
                        metadataJson: '{}',
                        downloadedAt: DateTime(2026, 12, 10),
                      ),
                    ],
                  ),
                  bookBySlug: _sampleBookMap,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('نامه به ققنوس'), findsOneWidget);
    expect(find.text('آماده‌ی مطالعه‌ی آفلاین'), findsOneWidget);
    expect(find.text('مطالعه'), findsOneWidget);
  });

  testWidgets('ProfileTabScreen renders 3-line receipt cards, 3-col tx tabs, modal & zero overflow at 360px',
      (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final snapshot = _sampleSnapshot();
    final orders = [
      const UserOrderRecord(
        orderCode: 'ADMIN-dont-look-behind-you-BA71A8-720458',
        status: 'completed',
        totalAmount: 0,
        provider: 'admin',
        createdAt: '2026-12-10T10:00:00Z',
        slug: 'dont-look-behind-you',
        slugs: ['dont-look-behind-you'],
      ),
      const UserOrderRecord(
        orderCode: 'ADMIN-exit-west-BA71A8-467993',
        status: 'completed',
        totalAmount: 0,
        provider: 'admin',
        createdAt: '2026-12-10T09:00:00Z',
        slug: 'exit-west',
        slugs: ['exit-west'],
      ),
      const UserOrderRecord(
        orderCode: 'ADMIN-letter-to-a-phoenix-BA71A8-035403',
        status: 'completed',
        totalAmount: 0,
        provider: 'admin',
        createdAt: '2026-12-09T09:00:00Z',
        slug: 'letter-to-a-phoenix',
        slugs: ['letter-to-a-phoenix'],
      ),
      const UserOrderRecord(
        orderCode: 'BUY-blessed-are-the-meekbots-BA71A8-1111',
        status: 'completed',
        totalAmount: 50000,
        provider: 'bitpay',
        createdAt: '2026-10-20T09:00:00Z',
        slug: 'letter-to-a-phoenix',
        slugs: ['letter-to-a-phoenix'],
      ),
      const UserOrderRecord(
        orderCode: 'BUY-pending-0001',
        status: 'pending',
        totalAmount: 60000,
        provider: 'bitpay',
        createdAt: '2026-12-10T08:00:00Z',
        slug: 'letter-to-a-phoenix',
        slugs: ['letter-to-a-phoenix'],
      ),
      const UserOrderRecord(
        orderCode: 'BUY-expired-0002',
        status: 'expired',
        totalAmount: 50000,
        provider: 'bitpay',
        createdAt: '2026-10-19T08:00:00Z',
        slug: 'letter-to-a-phoenix',
        slugs: ['letter-to-a-phoenix'],
      ),
    ];

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authProvider.overrideWith(() => _FakeAuthNotifier(_fakeUser())),
          librarySnapshotProvider
              .overrideWith(() => _FakeLibrarySnapshotNotifier(snapshot)),
          profileOrdersProvider.overrideWith((ref) async => orders),
          profileNewsletterProvider.overrideWith((ref) async => true),
        ],
        child: MaterialApp(
          theme: AsbTheme.light(),
          home: const Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(body: ProfileTabScreen()),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final subscribedText = tester.widget<Text>(find.text('شما عضو خبرنامه هستید.'));
    expect(subscribedText.style?.color, AsbColors.ochre);
    expect(find.textContaining('(شما عضو خبرنامه'), findsNothing);

    // Expand transactions
    final txRow = find.text('تراکنش‌ها');
    await tester.ensureVisible(txRow);
    await tester.pumpAndSettle();
    await tester.tap(txRow);
    await tester.pumpAndSettle();

    expect(find.text('پرداخت موفق'), findsWidgets);
    expect(find.text('در انتظار'), findsOneWidget);
    expect(find.text('ناموفق'), findsOneWidget);
    expect(find.text('۰ تومان'), findsWidgets);
    expect(find.text('نمایش همه‌ی تراکنش‌ها'), findsOneWidget);

    await tester.drag(find.byType(ListView).first, const Offset(0, -420));
    await tester.pumpAndSettle();
    final showAllBtn = find.text('نمایش همه‌ی تراکنش‌ها');
    await tester.ensureVisible(showAllBtn);
    await tester.pumpAndSettle();
    await tester.tap(showAllBtn);
    await tester.pumpAndSettle();
    expect(find.text('بستن'), findsOneWidget);
    expect(find.text('۵۰٬۰۰۰ تومان'), findsOneWidget);

    // Switch to closed tab & verify expired help callout
    final closedTab = find.text('ناموفق');
    await tester.ensureVisible(closedTab);
    await tester.pumpAndSettle();
    await tester.tap(closedTab);
    await tester.pumpAndSettle();
    expect(find.text('پایان مهلت پرداخت'), findsOneWidget);
    expect(find.textContaining('پشتیبانی نشر اسب'), findsOneWidget);

    // Switch to pending tab & verify action buttons
    final pendingTab = find.text('در انتظار').first;
    await tester.ensureVisible(pendingTab);
    await tester.pumpAndSettle();
    await tester.tap(pendingTab);
    await tester.pumpAndSettle();
    expect(find.text('بررسی پرداخت'), findsOneWidget);
    expect(find.text('لغو سفارش'), findsOneWidget);

    // Open Account Info modal & verify fields + delete door
    await tester.drag(find.byType(ListView).first, const Offset(0, 700));
    await tester.pumpAndSettle();
    final infoBtn = find.text('اطلاعات حساب').first;
    await tester.ensureVisible(infoBtn);
    await tester.pumpAndSettle();
    await tester.tap(infoBtn);
    await tester.pumpAndSettle();

    expect(find.text('نام و نام خانوادگی'), findsOneWidget);
    expect(find.text('ذخیره'), findsOneWidget);
    expect(find.text('نشانی ایمیل'), findsOneWidget);
    expect(find.text('شماره‌ی همراه'), findsOneWidget);
    expect(find.text('حذف حساب کاربری'), findsOneWidget);

    await tester.tap(find.byTooltip('بستن').first);
    await tester.pumpAndSettle();
    expect(find.text('حذف حساب کاربری'), findsNothing);
  });

  testWidgets(
      'In-app back button and system back navigate cleanly across tabs, Library subviews, and root modals',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final snapshot = _sampleSnapshot();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authProvider.overrideWith(() => _FakeAuthNotifier(_fakeUser())),
          catalogProvider.overrideWith(_FakeEmptyCatalogNotifier.new),
          preorderProvider.overrideWith((_) async => PreorderData.empty),
          homeTopStatsProvider.overrideWith((_) async => const HomeTopStats()),
          searchIndexTagsProvider.overrideWith((_) async => const <String>[]),
          ownedSlugsProvider.overrideWith((_) async => const <String>{}),
          continueReadingProvider.overrideWith((_) async => const []),
          librarySnapshotProvider
              .overrideWith(() => _FakeLibrarySnapshotNotifier(snapshot)),
          profileOrdersProvider.overrideWith((_) async => const []),
          profileNewsletterProvider.overrideWith((_) async => false),
        ],
        child: const AsbpubApp(),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));

    // Home has no header back button
    expect(find.byTooltip('بازگشت'), findsNothing);

    // Go to Profile -> shows in-app header back button
    await tester.tap(find.text('حساب من'));
    await tester.pumpAndSettle();
    expect(find.text('طراح و توسعه‌دهنده: امیرمحمد شیرازیان'), findsOneWidget);
    expect(find.byTooltip('بازگشت'), findsOneWidget);

    // Open root modal -> system back closes only the modal, staying on Profile
    await tester.tap(find.text('اطلاعات حساب').first);
    await tester.pumpAndSettle();
    expect(find.text('حذف حساب کاربری'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('حذف حساب کاربری'), findsNothing);
    expect(find.text('طراح و توسعه‌دهنده: امیرمحمد شیرازیان'), findsOneWidget);

    // System back from Profile returns to Home instead of exiting
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byTooltip('بازگشت'), findsNothing);

    // Go to Profile and tap in-app back button -> returns to Home
    await tester.tap(find.text('حساب من'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('بازگشت'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('بازگشت'), findsNothing);

    // Go to Library -> open subview -> in-app back resets to Library home -> system back returns to Home
    await tester.tap(find.text('کتاب‌خانه'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('بازگشت'), findsOneWidget);
    await tester.tap(find.text('کتاب‌های من'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('بازگشت'), findsOneWidget);
    await tester.tap(find.byTooltip('بازگشت'));
    await tester.pumpAndSettle();
    expect(find.text('قفسه‌های من'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byTooltip('بازگشت'), findsNothing);
  });
}
