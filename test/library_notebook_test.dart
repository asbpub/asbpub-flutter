import 'package:asbpub_app/core/models/work_summary.dart';
import 'package:asbpub_app/core/theme/asb_theme.dart';
import 'package:asbpub_app/features/library/library_service.dart';
import 'package:asbpub_app/features/library/widgets/library_notebook_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final bookBySlug = {
    'court-jester': const WorkSummary(
      bookId: '1',
      slug: 'court-jester',
      title: 'شعبده‌باز دربار',
      author: 'نویسنده',
      translator: 'مترجم',
      url: '/short-story/a/court-jester',
      key: '/short-story/a/court-jester',
      cover: '',
      category: 'short-story',
      isPremium: false,
      price: 0,
      isReaderEnabled: true,
    ),
    'the-cranes': const WorkSummary(
      bookId: '2',
      slug: 'the-cranes',
      title: 'درناها',
      author: 'نویسنده',
      translator: 'مترجم',
      url: '/short-story/b/the-cranes',
      key: '/short-story/b/the-cranes',
      cover: '',
      category: 'short-story',
      isPremium: false,
      price: 0,
      isReaderEnabled: true,
    ),
  };

  final snapshot = LibrarySnapshot(
    annotations: const [
      LibraryAnnotationItem(
        id: 'hl-1',
        slug: 'court-jester',
        kind: 'note',
        paragraphId: 'p-1',
        selectedText: 'جمله‌ی برجسته‌شده',
        noteText: 'یادداشت شخصی روی داستان',
        color: 'ochre',
        createdAt: '2026-11-01T10:00:00Z',
      ),
    ],
    myComments: const [
      {
        'url': '/short-story/court-jester',
        'id': 'c1',
        'status': 'approved',
        'excerpt': 'عجب داستانی بود! بازم از این نویسنده و مترجم چیزی منتشر می‌شه؟',
        'date': '۱۷ آبان ۱۴۰۵',
        'created_at': 1793966400000,
      },
      {
        'url': '/short-story/the-cranes',
        'id': 'c2',
        'status': 'pending',
        'excerpt': 'قربان شما. کاش بیشتر ترجمه کنین.',
        'date': '۲۴ شهریور ۱۴۰۵',
        'created_at': 1789473600000,
      },
    ],
  );

  testWidgets('LibraryNotebookView renders backend excerpt/date in دیدگاه‌ها and includes comments in همه',
      (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: AsbTheme.light(),
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(
              body: SingleChildScrollView(
                child: LibraryNotebookView(
                  snapshot: snapshot,
                  bookBySlug: bookBySlug,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Under «همه», both works appear with combined counts.
    expect(find.text('شعبده‌باز دربار'), findsOneWidget);
    expect(find.text('۱ یادداشت · ۱ دیدگاه'), findsOneWidget);
    expect(find.text('درناها'), findsOneWidget);
    expect(find.text('۱ دیدگاه'), findsOneWidget);

    // Expanding «شعبده‌باز دربار» shows both its note and its comment.
    await tester.tap(find.text('شعبده‌باز دربار'));
    await tester.pumpAndSettle();
    expect(find.text('یادداشت شخصی روی داستان'), findsOneWidget);
    expect(
      find.text('عجب داستانی بود! بازم از این نویسنده و مترجم چیزی منتشر می‌شه؟'),
      findsOneWidget,
    );
    expect(find.text('۱۷ آبان ۱۴۰۵'), findsOneWidget);

    // Switching to «برجسته‌ها» excludes comments.
    await tester.tap(find.text('برجسته‌ها'));
    await tester.pumpAndSettle();
    expect(
      find.text('عجب داستانی بود! بازم از این نویسنده و مترجم چیزی منتشر می‌شه؟'),
      findsNothing,
    );

    // Switching to «دیدگاه‌ها» shows both comments with backend excerpt and date.
    await tester.tap(find.text('دیدگاه‌ها'));
    await tester.pumpAndSettle();
    expect(
      find.text('عجب داستانی بود! بازم از این نویسنده و مترجم چیزی منتشر می‌شه؟'),
      findsOneWidget,
    );
    expect(find.text('قربان شما. کاش بیشتر ترجمه کنین.'), findsOneWidget);
    expect(find.text('۱۷ آبان ۱۴۰۵'), findsOneWidget);
    expect(find.text('۲۴ شهریور ۱۴۰۵'), findsOneWidget);
    expect(find.text('تأییدشده'), findsOneWidget);
    expect(find.text('در انتظار تأیید'), findsOneWidget);
  });
}
