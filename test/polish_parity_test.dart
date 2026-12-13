import 'package:asbpub_app/core/models/work_detail.dart';
import 'package:asbpub_app/core/theme/asb_theme.dart';
import 'package:asbpub_app/core/theme/asb_tokens.dart';
import 'package:asbpub_app/core/theme/theme_controller.dart';
import 'package:asbpub_app/features/auth/auth_modal.dart';
import 'package:asbpub_app/features/shell/launch_horse_overlay.dart';
import 'package:asbpub_app/features/work/excerpt_deck.dart';
import 'package:asbpub_app/shared/widgets/asb_icons.dart';
import 'package:asbpub_app/shared/widgets/asb_support_animations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('AsbIcons.shelfBooks contains complete bookshelf SVG with hollow legs',
      () {
    expect(AsbIcons.shelfBooks, contains('viewBox="0 0 50 50"'));
    // Full slanted books, shelf plank, and both hollow legs must be present.
    expect(AsbIcons.shelfBooks, contains('38.8125 9.1875'));
    expect(AsbIcons.shelfBooks, contains('41.5 45'));
  });

  testWidgets('AsbExcerptDeck renders 2-stage transition and clean sheet head',
      (tester) async {
    final longText = List.filled(
      14,
      'متن طولانی برای بررسی نمایش دکمه‌ی ادامه و برگهٔ پیش‌نمایش.',
    ).join(' ');
    final items = [
      WorkExcerpt(text: longText, source: 'برش اول'),
      const WorkExcerpt(text: 'برش دوم کوتاه', source: 'صفحه‌ی ۲۲'),
      const WorkExcerpt(text: 'برش سوم کوتاه', source: ''),
    ];

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: AsbTheme.light(),
          home: Scaffold(
            body: Directionality(
              textDirection: TextDirection.rtl,
              child: AsbExcerptDeck(
                workTitle: 'دو دسته‌گُل رز',
                items: items,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    final labelFinder = find.text('برش‌هایی از «دو دسته‌گُل رز»');
    expect(labelFinder, findsOneWidget);
    final labelText = tester.widget<Text>(labelFinder);
    expect(labelText.style?.fontFamily, AsbFonts.ui);
    expect(labelText.style?.fontSize, 12.8);

    expect(find.text('۱ از ۳'), findsOneWidget);

    // Advance via next button: 230ms leave + 350ms settle.
    await tester.tap(find.byKey(const ValueKey<String>('excerpt_next_btn')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.text('۲ از ۳'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 380));
    expect(find.text('برش دوم کوتاه'), findsOneWidget);

    // Return to first excerpt and open bottom sheet.
    await tester.tap(find.byKey(const ValueKey<String>('excerpt_prev_btn')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    await tester.pump(const Duration(milliseconds: 380));
    expect(find.text('۱ از ۳'), findsOneWidget);

    await tester.tap(find.text('ادامه'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(
      find.byKey(const ValueKey<String>('excerpt_sheet_close_btn')),
      findsOneWidget,
    );
    // Sheet head carries only the close button, not a repeated title.
    expect(find.text('دو دسته‌گُل رز'), findsNothing);
  });

  testWidgets('AsbAuthModalBox matches 1:1 title, fields, and top-left close',
      (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: AsbTheme.light(),
          home: const Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(
              body: Center(child: AsbAuthModalBox()),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    final titleFinder = find.text('ورود | ثبت‌نام');
    expect(titleFinder, findsOneWidget);
    expect(tester.widget<Text>(titleFinder).style?.fontSize, 24);

    final emailField = tester.widget<TextField>(find.byType(TextField).first);
    expect(emailField.style?.fontFamily, AsbFonts.primary);
    expect(emailField.style?.fontSize, 15.2);

    expect(
      find.byKey(const ValueKey<String>('auth_close_btn')),
      findsOneWidget,
    );
  });

  testWidgets('Ambient animations mount and dispose cleanly without lingering timers',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AsbTheme.light(),
        home: const Scaffold(
          body: Column(
            children: [
              SizedBox(width: 80, height: 24, child: AsbPillSheenOverlay()),
              AsbSupportHeartIcon(),
              AsbSupportSweepLine(),
              AsbWigglingGiftIcon(),
            ],
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 750));

    // Replace widget tree to verify clean disposal cancels all pending timers.
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets(
      'AsbLaunchHorseOverlay holds, hides target during flight, and lands cleanly',
      (tester) async {
    final targetKey = GlobalKey();
    final flightStates = <bool>[];

    await tester.pumpWidget(
      MaterialApp(
        theme: AsbTheme.light(),
        home: Stack(
          children: [
            Scaffold(
              body: Align(
                alignment: Alignment.bottomCenter,
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: SizedBox(
                    key: targetKey,
                    width: 32,
                    height: 32,
                  ),
                ),
              ),
            ),
            AsbLaunchHorseOverlay(
              targetHorseKey: targetKey,
              forceShowForTest: true,
              onFlightChanged: flightStates.add,
            ),
          ],
        ),
      ),
    );

    // Hold phase (320ms)
    await tester.pump();
    expect(flightStates, isEmpty);

    // Flight starts after 320ms hold
    await tester.pump(const Duration(milliseconds: 350));
    expect(flightStates, [true]);

    // Flight + 70ms crossfade finishes cleanly
    await tester.pump(const Duration(milliseconds: 800));
    expect(flightStates, [true, false]);
  });

  test('ThemeModeNotifier defaults to system and persists manual toggle', () async {
    SharedPreferences.setMockInitialValues({});
    final container = ProviderContainer();
    addTearDown(container.dispose);

    expect(container.read(themeModeProvider), ThemeMode.system);
    await container.read(themeModeProvider.notifier).toggle();
    final toggled = container.read(themeModeProvider);
    expect(toggled, isNot(ThemeMode.system));
    await container.read(themeModeProvider.notifier).toggle();
    expect(container.read(themeModeProvider), isNot(toggled));
  });

  testWidgets(
      'AsbExcerptDeck applies ShaderMask fade only when excerpt overflows 5 lines',
      (tester) async {
    final longText = List.filled(
      14,
      'متن طولانی برای آزمایش محوشدگی سطر آخر برش روی صفحه‌ی اثر.',
    ).join(' ');

    await tester.pumpWidget(
      MaterialApp(
        theme: AsbTheme.light(),
        home: Scaffold(
          body: Directionality(
            textDirection: TextDirection.rtl,
            child: AsbExcerptDeck(
              workTitle: 'برش آزمایشی',
              items: [
                WorkExcerpt(text: longText, source: 'صفحه‌ی ۱'),
                const WorkExcerpt(text: 'برش کوتاه دو خطی.', source: 'صفحه‌ی ۲'),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.byType(ShaderMask), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey<String>('excerpt_next_btn')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    await tester.pump(const Duration(milliseconds: 380));

    expect(find.byType(ShaderMask), findsNothing);
  });
}
