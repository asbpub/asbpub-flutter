import 'dart:io';

import 'package:asbpub_app/core/services/app_link_handler.dart';
import 'package:asbpub_app/core/theme/asb_theme.dart';
import 'package:asbpub_app/features/catalog/category_archive_screen.dart';
import 'package:asbpub_app/core/models/work_summary.dart';
import 'package:asbpub_app/features/reader/reader_screen.dart';
import 'package:asbpub_app/shared/widgets/asb_site_footer.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('isReaderFindShortcut matches Ctrl+F on English and Persian layouts', () {
    const ctrlFEn = KeyDownEvent(
      physicalKey: PhysicalKeyboardKey.keyF,
      logicalKey: LogicalKeyboardKey.keyF,
      timeStamp: Duration.zero,
    );
    const ctrlBFa = KeyDownEvent(
      physicalKey: PhysicalKeyboardKey.keyF,
      logicalKey: LogicalKeyboardKey(0x0628), // Persian ب on F key
      timeStamp: Duration.zero,
    );
    const keyUpF = KeyUpEvent(
      physicalKey: PhysicalKeyboardKey.keyF,
      logicalKey: LogicalKeyboardKey.keyF,
      timeStamp: Duration.zero,
    );

    expect(
      isReaderFindShortcut(ctrlFEn, isCtrlOrMetaPressed: true, isAltPressed: false),
      isTrue,
    );
    expect(
      isReaderFindShortcut(ctrlBFa, isCtrlOrMetaPressed: true, isAltPressed: false),
      isTrue,
    );
    expect(
      isReaderFindShortcut(keyUpF, isCtrlOrMetaPressed: true, isAltPressed: false),
      isFalse,
    );
    expect(
      isReaderFindShortcut(ctrlFEn, isCtrlOrMetaPressed: true, isAltPressed: true),
      isFalse,
    );
    expect(
      isReaderFindShortcut(ctrlFEn, isCtrlOrMetaPressed: false, isAltPressed: false),
      isFalse,
    );
  });

  test('isTranslatedWork detects translated vs original works cleanly', () {
    const orig = WorkSummary(
      bookId: '1',
      slug: 'a',
      title: 'اثر تألیفی',
      author: 'سارا',
      translator: '   ',
      url: '/short-story/a',
      key: 'short-story/a',
      cover: '',
      category: 'short-story/single',
      isPremium: false,
      price: 0,
      isReaderEnabled: true,
    );
    const trans = WorkSummary(
      bookId: '2',
      slug: 'b',
      title: 'اثر ترجمه',
      author: 'فردریک',
      translator: 'امیرمحمد',
      url: '/short-story/b',
      key: 'short-story/b',
      cover: '',
      category: 'short-story/single',
      isPremium: false,
      price: 0,
      isReaderEnabled: true,
    );
    expect(isTranslatedWork(orig), isFalse);
    expect(isTranslatedWork(trans), isTrue);
  });

  test('AsbAppLinkHandler resolves /terms route internally', () {
    final res = AsbAppLinkHandler.resolveUri(Uri.parse('https://www.asbpub.org/terms'));
    expect(res, isNotNull);
    expect(res!.routePath, '/terms');
  });

  testWidgets('AsbSiteFooter includes قوانین و مقررات link', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AsbTheme.light(),
        home: const Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            body: SingleChildScrollView(child: AsbSiteFooter()),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('قوانین و مقررات'), findsOneWidget);
  });

  test('home_screen omits حامی مالی stat and work_share_card uses بخوانید footer', () {
    final home = File('lib/features/home/home_screen.dart').readAsStringSync();
    expect(home.contains("label: 'حامی مالی'"), isFalse);

    final card = File('lib/features/work/work_share_card.dart').readAsStringSync();
    expect(card.contains("const footLabel = 'در نشر اسب بخوانید:';"), isTrue);
  });
}
