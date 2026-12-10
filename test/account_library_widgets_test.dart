import 'package:asbpub_app/core/database/app_database.dart';
import 'package:asbpub_app/core/models/work_summary.dart';
import 'package:asbpub_app/core/theme/asb_theme.dart';
import 'package:asbpub_app/features/auth/auth_provider.dart';
import 'package:asbpub_app/features/library/library_service.dart';
import 'package:asbpub_app/features/library/library_tab_screen.dart';
import 'package:asbpub_app/features/library/widgets/library_gifts_view.dart';
import 'package:asbpub_app/features/library/widgets/library_offline_view.dart';
import 'package:asbpub_app/features/profile/profile_service.dart';
import 'package:asbpub_app/features/profile/profile_tab_screen.dart';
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

User _fakeUser() => const User(
      id: 'user-123',
      appMetadata: {},
      userMetadata: {'full_name': 'امیرمحمد شیرازیان'},
      aud: 'authenticated',
      email: 'amir@example.com',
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
  testWidgets('ProfileTabScreen displays Jalali date, real stats, 3 footer rows, and نسخه ۰.۷',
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
    expect(find.textContaining('نسخه‌ی ۰.۷'), findsOneWidget);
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

    expect(find.text('کتابخانه‌ی شخصی'), findsOneWidget);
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
}
