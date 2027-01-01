import 'package:asbpub_app/core/models/work_summary.dart';
import 'package:asbpub_app/core/services/update_service.dart';
import 'package:asbpub_app/core/theme/asb_theme.dart';
import 'package:asbpub_app/features/library/library_service.dart';
import 'package:asbpub_app/features/library/widgets/library_books_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

const _epicac = WorkSummary(
  bookId: '1',
  slug: 'epicac',
  title: 'اپیکاک',
  author: 'کورت ونه‌گات',
  translator: '',
  url: '/stories/epicac/',
  key: '/stories/epicac/',
  cover: '',
  category: 'story',
  isPremium: false,
  price: 0,
  isReaderEnabled: true,
);

Future<void> _openEpicacMenu(
  WidgetTester tester,
  LibrarySnapshot snapshot,
) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        availableUpdateProvider.overrideWith((ref) async => null),
        librarySnapshotProvider.overrideWith(() => _StaticLibNotifier(snapshot)),
      ],
      child: MaterialApp(
        theme: AsbTheme.dark(),
        home: Scaffold(
          body: SingleChildScrollView(
            child: LibraryBooksGridView(
              snapshot: snapshot,
              bookBySlug: const {'epicac': _epicac},
              headingTitle: 'همه',
              slugs: const ['epicac'],
              onBackToHome: () {},
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.byIcon(Icons.more_horiz_rounded));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'Finished work with no custom shelves hides want-to-read & shelf header and shows مطالعه‌ی دوباره',
    (tester) async {
      const snapshot = LibrarySnapshot(
        ownedSlugs: ['epicac'],
        savedSlugs: ['epicac'],
        progressItems: [
          LibraryProgressItem(
            slug: 'epicac',
            percentage: 100,
            isCompleted: true,
          ),
        ],
      );

      await _openEpicacMenu(tester, snapshot);

      expect(find.text('آن‌چه می‌خواهم مطالعه کنم'), findsNothing);
      expect(find.text('افزودن به قفسه'), findsNothing);
      expect(find.text('مطالعه‌ی دوباره'), findsOneWidget);
      expect(find.text('خواندن دوباره'), findsNothing);
    },
  );

  testWidgets(
    'Finished work with custom shelves still hides want-to-read but keeps shelf header and custom shelves',
    (tester) async {
      const snapshot = LibrarySnapshot(
        ownedSlugs: ['epicac'],
        savedSlugs: ['epicac'],
        progressItems: [
          LibraryProgressItem(
            slug: 'epicac',
            percentage: 100,
            isCompleted: true,
          ),
        ],
        customShelves: [
          ReadingShelf(id: 's1', name: 'برگزیده‌ها'),
        ],
      );

      await _openEpicacMenu(tester, snapshot);

      expect(find.text('آن‌چه می‌خواهم مطالعه کنم'), findsNothing);
      expect(find.text('افزودن به قفسه'), findsOneWidget);
      expect(find.text('برگزیده‌ها'), findsOneWidget);
      expect(find.text('مطالعه‌ی دوباره'), findsOneWidget);
    },
  );

  testWidgets(
    'Unfinished work still shows want-to-read, shelf header, and مطالعه کرده‌ام',
    (tester) async {
      const snapshot = LibrarySnapshot(
        ownedSlugs: ['epicac'],
        savedSlugs: ['epicac'],
      );

      await _openEpicacMenu(tester, snapshot);

      expect(find.text('افزودن به قفسه'), findsOneWidget);
      expect(find.text('آن‌چه می‌خواهم مطالعه کنم'), findsOneWidget);
      expect(find.text('مطالعه کرده‌ام'), findsOneWidget);
    },
  );
}

class _StaticLibNotifier extends LibrarySnapshotNotifier {
  _StaticLibNotifier(this._snap);
  final LibrarySnapshot _snap;

  @override
  Future<LibrarySnapshot> build() async => _snap;
}
