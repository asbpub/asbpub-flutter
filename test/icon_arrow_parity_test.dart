import 'package:asbpub_app/core/models/series_model.dart';
import 'package:asbpub_app/core/models/work_summary.dart';
import 'package:asbpub_app/core/providers/catalog_providers.dart';
import 'package:asbpub_app/core/theme/asb_theme.dart';
import 'package:asbpub_app/features/auth/auth_provider.dart';
import 'package:asbpub_app/features/catalog/categories_screen.dart';
import 'package:asbpub_app/features/home/widgets/free_week_widgets.dart';
import 'package:asbpub_app/features/library/library_service.dart';
import 'package:asbpub_app/features/library/library_tab_screen.dart';
import 'package:asbpub_app/features/profile/profile_service.dart';
import 'package:asbpub_app/features/profile/profile_tab_screen.dart';
import 'package:asbpub_app/shared/widgets/asb_icons.dart';
import 'package:asbpub_app/shared/widgets/asb_support_animations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _StaticCatalogNotifier extends CatalogNotifier {
  _StaticCatalogNotifier(this.stateValue);
  final CatalogState stateValue;

  @override
  CatalogState build() => stateValue;

  @override
  Future<void> refresh() async {}
}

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

WorkSummary _sampleWork() => const WorkSummary(
      bookId: 'w1',
      slug: 'the-fight',
      title: 'مبارزه',
      author: 'شروود اندرسون',
      translator: '',
      url: '/short-story/single/sherwood-anderson/the-fight',
      key: '/short-story/single/sherwood-anderson/the-fight',
      cover: '',
      category: 'short-story/single',
      isPremium: false,
      price: 0,
      isReaderEnabled: true,
    );

User _fakeUser() => User(
      id: 'u1',
      appMetadata: const {},
      userMetadata: const {'full_name': 'خواننده‌ی آزمایشی'},
      aud: 'authenticated',
      email: 'reader@example.com',
      createdAt: '2026-01-01T00:00:00Z',
    );

void main() {
  test('canonical AsbIcons constants are unified and collision-free', () {
    expect(AsbIcons.gift, equals(AsbIcons.libTileGifts));
    expect(AsbIcons.notebook, isNot(equals(AsbIcons.pencil)));
    expect(AsbIcons.notePage, isNot(equals(AsbIcons.commentBubble)));
    expect(AsbIcons.newsletterMail, isNot(equals(AsbIcons.contactMail)));
    expect(AsbIcons.receipt, isNot(equals(AsbIcons.giftCardOutline)));
    expect(AsbIcons.libTileRead, isNot(equals(AsbIcons.checkCircle)));
    expect(AsbIcons.libTileBooks, isNot(equals(AsbIcons.novel)));
    expect(AsbIcons.seriesStack, isNot(equals(AsbIcons.novelette)));
    expect(AsbIcons.novel, isNot(equals(AsbIcons.myBooks)));
  });

  testWidgets(
      'CategoriesScreen uses AsbIcons.seriesStack, AsbSupportHeartIcon, and non-mirrored chevrons',
      (tester) async {
    final work = _sampleWork();
    final catalog = CatalogState(
      books: [work],
      series: [
        SeriesModel(
          slug: 'sample-series',
          name: 'مجموعه‌ی نمونه',
          author: 'شروود اندرسون',
          authorSlug: 'sherwood-anderson',
          authorCount: 1,
          translator: '',
          translatorSlug: '',
          translatorCount: 0,
          works: const [
            SeriesWorkItem(
              bookId: 'w1',
              slug: 'the-fight',
              order: 1,
              title: 'مبارزه',
              author: 'شروود اندرسون',
              translator: '',
              url: '/short-story/single/sherwood-anderson/the-fight',
              key: '/short-story/single/sherwood-anderson/the-fight',
              cover: '',
              category: 'short-story/single',
              isPremium: false,
              price: 0,
              readingTime: 10,
            ),
          ],
        ),
      ],
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          catalogProvider.overrideWith(() => _StaticCatalogNotifier(catalog)),
        ],
        child: MaterialApp(
          theme: AsbTheme.dark(),
          home: const Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(body: CategoriesScreen()),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.byIcon(Icons.chevron_left_rounded), findsNothing);
    expect(find.byType(AsbSupportHeartIcon), findsOneWidget);
    expect(
      find.byWidgetPredicate(
        (w) => w is AsbSvgIcon && w.svg == AsbIcons.seriesStack,
      ),
      findsOneWidget,
    );
    expect(
      find.byWidgetPredicate(
        (w) => w is AsbSvgIcon && w.svg == AsbIcons.chevronLeft,
      ),
      findsAtLeastNWidgets(3),
    );
  });

  testWidgets(
      'ProfileTabScreen uses unified icons and AsbAnimatedLeftArrow on streak card',
      (tester) async {
    const snap = LibrarySnapshot(ownedSlugs: ['the-fight']);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authProvider.overrideWith(() => _FakeAuthNotifier(_fakeUser())),
          librarySnapshotProvider
              .overrideWith(() => _FakeLibrarySnapshotNotifier(snap)),
          profileOrdersProvider.overrideWith((_) async => const []),
          profileNewsletterProvider.overrideWith((_) async => true),
          catalogProvider.overrideWith(
            () => _StaticCatalogNotifier(CatalogState(books: [_sampleWork()])),
          ),
        ],
        child: MaterialApp(
          theme: AsbTheme.dark(),
          home: const Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(body: ProfileTabScreen()),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.byType(AsbAnimatedLeftArrow), findsOneWidget);
    expect(find.byIcon(Icons.chevron_left_rounded), findsNothing);
    expect(
      find.byWidgetPredicate(
        (w) => w is AsbSvgIcon && w.svg == AsbIcons.libTileBooks,
      ),
      findsOneWidget,
    );
    expect(
      find.byWidgetPredicate(
        (w) => w is AsbSvgIcon && w.svg == AsbIcons.notebook,
      ),
      findsOneWidget,
    );
    expect(
      find.byWidgetPredicate(
        (w) => w is AsbSvgIcon && w.svg == AsbIcons.receipt,
      ),
      findsOneWidget,
    );
    expect(
      find.byWidgetPredicate(
        (w) => w is AsbSvgIcon && w.svg == AsbIcons.newsletterMail,
      ),
      findsOneWidget,
    );
  });

  testWidgets(
      'LibraryTabScreen renders AsbSeeAllButton on reading row and unified tile icons',
      (tester) async {
    const snap = LibrarySnapshot(
      ownedSlugs: ['the-fight'],
      progressItems: [
        LibraryProgressItem(
          slug: 'the-fight',
          percentage: 42,
          updatedAt: '2026-12-18T10:00:00Z',
        ),
      ],
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authProvider.overrideWith(() => _FakeAuthNotifier(_fakeUser())),
          librarySnapshotProvider
              .overrideWith(() => _FakeLibrarySnapshotNotifier(snap)),
          catalogProvider.overrideWith(
            () => _StaticCatalogNotifier(CatalogState(books: [_sampleWork()])),
          ),
        ],
        child: MaterialApp(
          theme: AsbTheme.dark(),
          home: const Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(body: LibraryTabScreen()),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.byType(AsbSeeAllButton), findsOneWidget);
    expect(
      find.byWidgetPredicate(
        (w) => w is AsbSvgIcon && w.svg == AsbIcons.notebook,
      ),
      findsOneWidget,
    );
    expect(
      find.byWidgetPredicate(
        (w) => w is AsbSvgIcon && w.svg == AsbIcons.bookmarkPlus,
      ),
      findsOneWidget,
    );
    expect(
      find.byWidgetPredicate(
        (w) => w is AsbSvgIcon && w.svg == AsbIcons.libTileBooks,
      ),
      findsOneWidget,
    );
  });
}
