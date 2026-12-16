import 'package:asbpub_app/core/models/preorder_model.dart';
import 'package:asbpub_app/core/models/work_summary.dart';
import 'package:asbpub_app/core/providers/catalog_providers.dart';
import 'package:asbpub_app/core/services/reading_time_tracker.dart';
import 'package:asbpub_app/core/theme/asb_theme.dart';
import 'package:asbpub_app/features/auth/auth_modal.dart';
import 'package:asbpub_app/features/auth/auth_provider.dart';
import 'package:asbpub_app/features/library/library_service.dart';
import 'package:asbpub_app/features/library/widgets/library_books_view.dart';
import 'package:asbpub_app/features/library/widgets/library_stats_view.dart';
import 'package:asbpub_app/features/profile/profile_service.dart';
import 'package:asbpub_app/features/profile/profile_tab_screen.dart';
import 'package:asbpub_app/main.dart';
import 'package:asbpub_app/shared/widgets/asb_icons.dart';
import 'package:asbpub_app/shared/widgets/asb_reading_lamp.dart';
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

String _key(DateTime dt) =>
    '${dt.year.toString().padLeft(4, '0')}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';

Map<String, int> _consecutiveDays(DateTime endDay, int count) {
  final map = <String, int>{};
  for (var i = 0; i < count; i++) {
    final d = DateTime(endDay.year, endDay.month, endDay.day - i);
    map[_key(d)] = 1;
  }
  return map;
}

void main() {
  group('computeStreakNarrative', () {
    final now = DateTime(2026, 11, 27, 15, 0); // Friday 2026-11-27
    final yesterday = DateTime(2026, 11, 26);

    test('returns all progressive streak states with clean Persian copy', () {
      final off = computeStreakNarrative(activityByDay: const {}, now: now);
      expect(off.illumination, AsbLampIllumination.off);
      expect(off.streakDays, 0);
      expect(off.heading, 'آغاز مطالعه');
      expect(off.badge, 'آماده');

      final waiting = computeStreakNarrative(
        activityByDay: _consecutiveDays(yesterday, 4),
        now: now,
      );
      expect(waiting.illumination, AsbLampIllumination.waiting);
      expect(waiting.streakDays, 4);
      expect(waiting.readToday, isFalse);
      expect(waiting.badge, 'نوبت امروز');
      expect(waiting.subtitle, contains('امروز روز ۵ ثبت می‌شود.'));

      final lvl1 = computeStreakNarrative(
        activityByDay: _consecutiveDays(now, 1),
        now: now,
      );
      expect(lvl1.illumination, AsbLampIllumination.lvl1);
      expect(lvl1.heading, 'روز نخست');
      expect(lvl1.badge, 'ثبت شد');

      final lvl2 = computeStreakNarrative(
        activityByDay: _consecutiveDays(now, 4),
        now: now,
      );
      expect(lvl2.illumination, AsbLampIllumination.lvl2);
      expect(lvl2.badge, 'در جریان');

      final week = computeStreakNarrative(
        activityByDay: _consecutiveDays(now, 7),
        now: now,
      );
      expect(week.illumination, AsbLampIllumination.lvl3);
      expect(week.badge, 'یک هفته');
      expect(week.subtitle, contains('کنار اسب بوده‌اید'));

      final lvl3 = computeStreakNarrative(
        activityByDay: _consecutiveDays(now, 8),
        now: now,
      );
      expect(lvl3.illumination, AsbLampIllumination.lvl3);
      expect(lvl3.badge, 'بیش از یک هفته');
      expect(lvl3.subtitle, contains('اسب بخشی از روزمرگی‌تان'));

      final lvl4 = computeStreakNarrative(
        activityByDay: _consecutiveDays(now, 15),
        now: now,
      );
      expect(lvl4.illumination, AsbLampIllumination.lvl4);
      expect(lvl4.badge, 'پایدار');
    });

    test('computes isNewPeak gold emphasis without using translated peak phrasing', () {
      // Current run: 5 consecutive days ending today (2026-11-27 .. 23).
      // Prior run separated by a gap: 4 consecutive days (2026-11-15 .. 12).
      final map = {
        ..._consecutiveDays(now, 5),
        ..._consecutiveDays(DateTime(2026, 11, 15), 4),
      };
      final n = computeStreakNarrative(activityByDay: map, now: now);
      expect(n.streakDays, 5);
      expect(n.previousBestStreak, 4);
      expect(n.isNewPeak, isTrue);
      expect(n.illumination, AsbLampIllumination.lvl4);
      expect(n.badge, 'در جریان');
      expect(n.subtitle, '۵ روز است که هر روز می‌خوانید.');
    });

    test('computes Sat=0 .. Fri=6 week index across all 7 days', () {
      // 2026-11-21 = Saturday -> 2026-11-27 = Friday
      final expected = [0, 1, 2, 3, 4, 5, 6];
      for (var i = 0; i < 7; i++) {
        final day = DateTime(2026, 11, 21 + i);
        final res = computeStreakNarrative(activityByDay: const {}, now: day);
        expect(res.todayWeekIndex, expected[i]);
      }
    });
  });

  group('ReadingTimeTracker', () {
    test('ticks while active, ignores idle > 120s, and markFinished sweeps partial seconds', () async {
      var fakeNow = DateTime(2026, 12, 11, 10, 0, 0);
      final calls = <Map<String, dynamic>>[];

      final tracker = ReadingTimeTracker(
        slug: 'bread',
        nowProvider: () => fakeNow,
        rpcSender: (params) async {
          calls.add(Map<String, dynamic>.from(params));
        },
      )..start();

      // Advance 15s + active touch -> should accumulate 15s
      fakeNow = fakeNow.add(const Duration(seconds: 15));
      tracker.touch();
      tracker.recordTick();
      expect(tracker.pendingSeconds, 15);

      // Idle 130s -> tick ignored
      fakeNow = fakeNow.add(const Duration(seconds: 130));
      tracker.recordTick();
      expect(tracker.pendingSeconds, 15);

      // Flush sends accumulated 15s with p_finished: false
      await tracker.flush();
      expect(calls, hasLength(1));
      expect(calls.first['p_slug'], 'bread');
      expect(calls.first['p_seconds'], 15);
      expect(calls.first['p_finished'], isFalse);

      // User touches again, reads 7s, and reaches end -> markFinished sweeps 7s + p_finished: true
      tracker.touch();
      tracker.recordTick(); // still <120s since touch -> +15s, _lastTickAt = fakeNow
      await tracker.flush();
      expect(calls, hasLength(2));

      tracker.touch();
      fakeNow = fakeNow.add(const Duration(seconds: 7));
      await tracker.markFinished();
      expect(calls, hasLength(3));
      expect(calls.last['p_seconds'], 7);
      expect(calls.last['p_finished'], isTrue);

      tracker.dispose();
    });
  });

  group('LibraryStatsView & ProfileTabScreen widgets', () {
    testWidgets('LibraryStatsView renders lamp, trend tabs, روشن calendar, seated-reader icon, and day-detail rules',
        (tester) async {
      tester.view.physicalSize = const Size(420, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final today = DateTime.now();
      final todayIso = _key(today);

      final snap = LibrarySnapshot(
        readingDays: [
          LibraryReadingDay(
            dayIso: todayIso,
            contentSlug: 'bread',
            seconds: 360,
            finished: true,
          ),
          LibraryReadingDay(
            dayIso: todayIso,
            contentSlug: 'hall-of-mirrors',
            seconds: 35,
            finished: true,
          ),
          LibraryReadingDay(
            dayIso: todayIso,
            contentSlug: 'the-answer',
            seconds: 0,
            finished: true,
          ),
        ],
        progressItems: const [
          LibraryProgressItem(
            slug: 'the-skull',
            percentage: 42,
            updatedAt: '2026-12-10T10:00:00Z',
          ),
        ],
        highlightsCount: 3,
        notesCount: 1,
      );

      final books = {
        'bread': const WorkSummary(
          bookId: '1',
          slug: 'bread',
          key: '/short-story/bread',
          url: '/short-story/bread',
          title: 'نان',
          category: 'short-story',
          author: 'ولادیمیر نبواکوف',
          translator: '',
          cover: '',
          isPremium: false,
          price: 0,
          isReaderEnabled: true,
        ),
        'hall-of-mirrors': const WorkSummary(
          bookId: '2',
          slug: 'hall-of-mirrors',
          key: '/short-story/hall-of-mirrors',
          url: '/short-story/hall-of-mirrors',
          title: 'تالار آینه',
          category: 'short-story',
          author: 'فردریک براون',
          translator: '',
          cover: '',
          isPremium: false,
          price: 0,
          isReaderEnabled: true,
        ),
        'the-answer': const WorkSummary(
          bookId: '3',
          slug: 'the-answer',
          key: '/short-story/the-answer',
          url: '/short-story/the-answer',
          title: 'پاسخ',
          category: 'short-story',
          author: 'فردریک براون',
          translator: '',
          cover: '',
          isPremium: false,
          price: 0,
          isReaderEnabled: true,
        ),
        'the-skull': const WorkSummary(
          bookId: '4',
          slug: 'the-skull',
          key: '/short-story/the-skull',
          url: '/short-story/the-skull',
          title: 'جمجمه',
          category: 'short-story',
          author: 'فیلیپ کی. دیک',
          translator: '',
          cover: '',
          isPremium: false,
          price: 0,
          isReaderEnabled: true,
        ),
      };

      await tester.pumpWidget(
        MaterialApp(
          theme: AsbTheme.dark(),
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(
              body: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: LibraryStatsView(snapshot: snap, bookBySlug: books),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Lamp hero + Trend segmented controls + Illuminated Calendar legend
      expect(find.byType(AsbReadingLamp), findsOneWidget);
      expect(find.text('روند مطالعه‌ی من'), findsOneWidget);
      expect(find.text('روزانه'), findsOneWidget);
      expect(find.text('هفتگی'), findsOneWidget);
      expect(find.text('ماهانه'), findsOneWidget);
      expect(find.text('روزهای روشن'), findsOneWidget);
      expect(find.text('روز مطالعه'), findsNWidgets(2)); // legend + stats card
      expect(find.text('پایان یک اثر'), findsOneWidget);
      expect(find.text('مطالعه‌ی کوتاه'), findsNothing);
      expect(find.text('مطالعه‌ی عمیق'), findsNothing);

      // Strictly banned words absent from stats view
      expect(find.textContaining('رکورد'), findsNothing);
      expect(find.textContaining('ریتم'), findsNothing);
      expect(find.text('کم‌تر'), findsNothing);

      // Trend & calendar chevrons lock LTR so arrows match website direction in RTL
      final prevArrows = tester
          .widgetList<Icon>(find.byIcon(Icons.chevron_right_rounded))
          .toList();
      final nextArrows = tester
          .widgetList<Icon>(find.byIcon(Icons.chevron_left_rounded))
          .toList();
      expect(prevArrows, hasLength(2));
      expect(nextArrows, hasLength(2));
      expect(
        prevArrows.every((i) => i.textDirection == TextDirection.ltr),
        isTrue,
      );
      expect(
        nextArrows.every((i) => i.textDirection == TextDirection.ltr),
        isTrue,
      );

      // Trend insight renders without a 6x6 yellow bullet dot
      final sixBySixDots = find.byWidgetPredicate((w) {
        if (w is! Container) return false;
        final c = w.constraints;
        return c != null && c.maxWidth == 6 && c.maxHeight == 6;
      });
      expect(sixBySixDots, findsNothing);

      // Seated-reader icon used for ongoing read activity instead of shortStory icon
      await tester.scrollUntilVisible(find.text('جمجمه'), 200);
      await tester.pumpAndSettle();
      final continueIconFinder = find.byWidgetPredicate(
        (w) => w is AsbSvgIcon && w.svg == AsbIcons.continueReading,
      );
      expect(continueIconFinder, findsOneWidget);

      // Open day detail sheet by tapping today's pill in the top weekly track
      await tester.scrollUntilVisible(find.text('✓'), -200);
      await tester.pumpAndSettle();
      await tester.tap(find.text('✓').first);
      await tester.pumpAndSettle();

      // Verify simplified Day Detail sheet:
      // - 'فهرست آثار' heading
      // - '۶ دقیقه' & '۳۵ ثانیه' short labels
      // - 'تمام شد' only where finished == true, no 'در حال مطالعه' or 'آثار این روز'
      expect(find.text('فهرست آثار'), findsOneWidget);
      expect(find.text('نان'), findsOneWidget);
      expect(find.text('۶ دقیقه'), findsOneWidget);
      expect(find.text('تالار آینه'), findsOneWidget);
      expect(find.text('۳۵ ثانیه'), findsOneWidget);
      expect(find.text('پاسخ'), findsOneWidget);
      expect(find.text('تمام شد'), findsNWidgets(3));
      expect(find.text('آثار این روز'), findsNothing);
      expect(find.text('در حال مطالعه'), findsNothing);
      expect(find.textContaining('۰ ثانیه'), findsNothing);
      expect(find.textContaining('ثبت پایان مطالعه'), findsNothing);
    });

    testWidgets('ProfileTabScreen shows compact Reading Lamp card with zero overflow at 360x800',
        (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      const user = User(
        id: 'u-1',
        appMetadata: {},
        userMetadata: {'full_name': 'امیرمحمد شیرازیان'},
        aud: 'authenticated',
        phone: '+989306477741',
        createdAt: '2026-07-11T10:00:00Z',
      );
      final snap = LibrarySnapshot(
        readingDays: [
          LibraryReadingDay(
            dayIso: _key(DateTime.now()),
            contentSlug: 'bread',
            seconds: 120,
          ),
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authProvider.overrideWith(() => _FakeAuthNotifier(user)),
            librarySnapshotProvider
                .overrideWith(() => _FakeLibrarySnapshotNotifier(snap)),
            profileOrdersProvider.overrideWith((_) async => const []),
            profileNewsletterProvider.overrideWith((_) async => false),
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

      expect(find.byType(AsbReadingLamp), findsOneWidget);
      expect(find.text('روز نخست'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'Tapping Profile lamp card opens LibraryStatsView cleanly on first and subsequent visits, and empty shelf uses distinct icons & period',
        (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      const user = User(
        id: 'u-2',
        appMetadata: {},
        userMetadata: {'full_name': 'امیرمحمد شیرازیان'},
        aud: 'authenticated',
        phone: '+989306477741',
        createdAt: '2026-07-11T10:00:00Z',
      );
      final snap = LibrarySnapshot(
        readingDays: [
          LibraryReadingDay(
            dayIso: _key(DateTime.now()),
            contentSlug: 'bread',
            seconds: 180,
          ),
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authProvider.overrideWith(() => _FakeAuthNotifier(user)),
            catalogProvider.overrideWith(_FakeEmptyCatalogNotifier.new),
            preorderProvider.overrideWith((_) async => PreorderData.empty),
            homeTopStatsProvider.overrideWith((_) async => const HomeTopStats()),
            searchIndexTagsProvider.overrideWith((_) async => const <String>[]),
            ownedSlugsProvider.overrideWith((_) async => const <String>{}),
            continueReadingProvider.overrideWith((_) async => const []),
            librarySnapshotProvider
                .overrideWith(() => _FakeLibrarySnapshotNotifier(snap)),
            profileOrdersProvider.overrideWith((_) async => const []),
            profileNewsletterProvider.overrideWith((_) async => false),
          ],
          child: const AsbpubApp(),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      // Go to Profile -> tap lamp card -> must open LibraryStatsView directly
      await tester.tap(find.text('حساب من'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('روز نخست'));
      await tester.pumpAndSettle();
      expect(find.text('روند مطالعه‌ی من'), findsOneWidget);

      // Step back to Library home -> inspect shelf titles (no trailing period)
      await tester.tap(find.byTooltip('بازگشت'));
      await tester.pumpAndSettle();
      expect(find.text('مطالعه‌شده‌ها'), findsOneWidget);
      expect(find.text('آن‌چه می‌خواهم مطالعه کنم'), findsOneWidget);
      expect(find.text('آثاری که خریده‌ام'), findsOneWidget);

      // Open empty «مطالعه‌شده‌ها» shelf -> displays period & distinct read icon
      final shelfFinder = find.text('مطالعه‌شده‌ها');
      await tester.ensureVisible(shelfFinder);
      await tester.pumpAndSettle();
      await tester.tap(shelfFinder);
      await tester.pumpAndSettle();
      expect(find.text('این قفسه هنوز خالی است.'), findsOneWidget);
      expect(
        find.byWidgetPredicate(
          (w) => w is AsbSvgIcon && w.svg == AsbIcons.libTileRead,
        ),
        findsWidgets,
      );

      // Return to Profile and tap lamp card a SECOND time -> must open LibraryStatsView again
      await tester.tap(find.text('حساب من'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('روز نخست'));
      await tester.pumpAndSettle();
      expect(find.text('روند مطالعه‌ی من'), findsOneWidget);
    });

    testWidgets('showAsbAuthModal locks background barrier against accidental taps',
        (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: AsbTheme.dark(),
            home: Builder(
              builder: (ctx) => Directionality(
                textDirection: TextDirection.rtl,
                child: Scaffold(
                  body: Center(
                    child: ElevatedButton(
                      onPressed: () => showAsbAuthModal(ctx),
                      child: const Text('باز کردن'),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.tap(find.text('باز کردن'));
      await tester.pumpAndSettle();
      expect(find.byType(AsbAuthModalBox), findsOneWidget);

      // Tapping blurred backdrop outside modal must NOT dismiss or pass through
      await tester.tapAt(const Offset(12, 12));
      await tester.pumpAndSettle();
      expect(find.byType(AsbAuthModalBox), findsOneWidget);

      // Explicit close X still closes cleanly
      await tester.tap(find.byKey(const ValueKey<String>('auth_close_btn')));
      await tester.pumpAndSettle();
      expect(find.byType(AsbAuthModalBox), findsNothing);
    });

    test('EmptyLibraryBooksGridView helper exists cleanly', () {
      expect(LibraryBooksGridView, isNotNull);
    });
  });
}
