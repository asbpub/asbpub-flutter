import 'package:asbpub_app/core/theme/asb_theme.dart';
import 'package:asbpub_app/features/comments/comments_model.dart';
import 'package:asbpub_app/features/commerce/payment_service.dart';
import 'package:asbpub_app/features/gift/gift_card_widget.dart';
import 'package:asbpub_app/features/gift/gift_redeem_screen.dart';
import 'package:asbpub_app/features/library/library_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('WorkComment and OwnershipStatus parse Worker responses cleanly', () {
    final comment = WorkComment.fromJson({
      'id': '1700000',
      'url': '/main/novel/exit-west',
      'name': 'امیرمحمد شیرازیان',
      'text': 'سپاس از نگاه دقیق شما.',
      'date': '۱۸ آذر ۱۴۰۵',
      'timestamp': 1700000,
      'likes': 4,
      'role': 'مترجم',
    });

    expect(comment.isCreatorReply, isTrue);
    expect(comment.likes, 4);
    expect(comment.copyWith(likes: 5).likes, 5);

    final ownership = OwnershipStatus.fromJson({
      'owned': true,
      'accessType': 'gift',
      'senderName': 'دلبر',
    });
    expect(ownership.owned, isTrue);
    expect(ownership.senderName, 'دلبر');
  });

  test('normalizeGiftCode formats raw codes into GIFT-XXXX-XXXX', () {
    expect(normalizeGiftCode('giftabcd1234'), 'GIFT-ABCD-1234');
    expect(normalizeGiftCode('ab12-cd34'), 'GIFT-AB12-CD34');
    expect(normalizeGiftCode('GIFT-9988-7766'), 'GIFT-9988-7766');
  });

  testWidgets('AsbGiftCard renders all 5 themes cleanly in RTL', (tester) async {
    expect(GiftCardPalette.all.length, 5);
    for (final palette in GiftCardPalette.all) {
      await tester.pumpWidget(
        MaterialApp(
          theme: AsbTheme.light(),
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(
              body: Center(
                child: SizedBox(
                  width: 360,
                  child: AsbGiftCard(
                    bookTitle: 'خروجی غربی',
                    author: 'محسن حامد',
                    translator: 'امیرمحمد شیرازیان',
                    recipientName: 'سارا',
                    senderName: 'امیر',
                    message: 'لذت ببر!',
                    giftCode: 'GIFT-1234-ABCD',
                    themeId: palette.id,
                  ),
                ),
              ),
            ),
          ),
        ),
      );

      expect(find.byType(AsbGiftCard), findsOneWidget);
      final semantics = tester.getSemantics(find.byType(AsbGiftCard));
      expect(semantics.label, contains('«خروجی غربی»'));
      expect(semantics.label, contains('GIFT-1234-ABCD'));
      expect(semantics.label, contains('تقدیم به سارا، از طرف امیر.'));
    }
  });

  test('GiftMessageWordLimit and MaxWordsTextInputFormatter cap at 17 words', () {
    const sample17 =
        'تقدیم به ماه‌سا گیان که گیان‌ترین گیانِ دنیاست. اما حواست باشد که پشت‌سرت را هیچ‌وقت نگاه نکنی.';
    expect(GiftMessageWordLimit.countWords(sample17), 17);

    const formatter = MaxWordsTextInputFormatter();
    final okPaste = formatter.formatEditUpdate(
      TextEditingValue.empty,
      const TextEditingValue(text: sample17),
    );
    expect(okPaste.text, sample17);

    final blockedSpace = formatter.formatEditUpdate(
      const TextEditingValue(text: sample17),
      const TextEditingValue(text: '$sample17 '),
    );
    expect(blockedSpace.text, sample17);

    final blockedWord18 = formatter.formatEditUpdate(
      const TextEditingValue(text: sample17),
      const TextEditingValue(text: '$sample17 هرگز'),
    );
    expect(blockedWord18.text, sample17);
  });

  test('GiftCardPalette maps legacy theme names and LibraryGiftItem parses API rows', () {
    expect(GiftCardPalette.byId('night').id, 'night');
    expect(GiftCardPalette.byId('ink').id, 'night');
    expect(GiftCardPalette.byId('paper').id, 'paper');
    expect(GiftCardPalette.byId('cream').id, 'paper');
    expect(GiftCardPalette.byId('forest').id, 'night');
    expect(GiftCardPalette.byId('blue').id, 'blue');
    expect(GiftCardPalette.byId('red').id, 'red');

    final item = LibraryGiftItem.fromJson({
      'code': 'GIFT-9876-WXYZ',
      'status': 'redeemed',
      'content_slug': 'exit-west',
      'workTitle': 'خروجی غربی',
      'senderName': 'امیر',
      'recipientName': 'نیلوفر',
      'message': 'تقدیم به تو',
      'cardTheme': 'blue',
    });
    expect(item.code, 'GIFT-9876-WXYZ');
    expect(item.status, 'redeemed');
    expect(item.workTitle, 'خروجی غربی');
    expect(item.cardTheme, 'blue');
  });

  testWidgets('showAsbGiftCardPreviewSheet displays card before and after redeeming',
      (tester) async {
    const waitingGift = LibraryGiftItem(
      code: 'GIFT-2345-ABCD',
      status: 'pending',
      contentSlug: 'exit-west',
      workTitle: 'خروجی غربی',
      senderName: 'امیر',
      recipientName: 'دانا',
      message: 'هدیه‌ی پیش از دریافت',
      cardTheme: 'night',
      isWaiting: true,
    );

    var redeemedTapped = false;
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: AsbTheme.light(),
          home: Scaffold(
            body: Builder(
              builder: (ctx) => Center(
                child: ElevatedButton(
                  onPressed: () => showAsbGiftCardPreviewSheet(
                    ctx,
                    gift: waitingGift,
                    readOnly: true,
                    onRedeem: () => redeemedTapped = true,
                  ),
                  child: const Text('مشاهده‌ی کارت'),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('مشاهده‌ی کارت'));
    await tester.pumpAndSettle();

    expect(find.text('کارت هدیه‌ی شما'), findsOneWidget);
    expect(
      find.byWidgetPredicate(
        (w) => w is AsbGiftCard && w.message == 'هدیه‌ی پیش از دریافت',
      ),
      findsOneWidget,
    );
    expect(find.text('دریافت هدیه'), findsOneWidget);
    expect(find.text('اشتراک‌گذاری کارت'), findsOneWidget);
    expect(find.text('بارگیری تصویر کارت'), findsOneWidget);

    await tester.tap(find.text('دریافت هدیه'));
    await tester.pumpAndSettle();
    expect(redeemedTapped, isTrue);
  });
}
