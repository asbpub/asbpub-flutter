import 'package:asbpub_app/core/theme/asb_theme.dart';
import 'package:asbpub_app/features/comments/comments_model.dart';
import 'package:asbpub_app/features/commerce/payment_service.dart';
import 'package:asbpub_app/features/gift/gift_card_widget.dart';
import 'package:asbpub_app/features/gift/gift_redeem_screen.dart';
import 'package:flutter/material.dart';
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

  testWidgets('AsbGiftCard renders all 4 themes cleanly in RTL', (tester) async {
    for (final palette in GiftCardPalette.all) {
      await tester.pumpWidget(
        MaterialApp(
          theme: AsbTheme.light(),
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(
              body: Center(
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
      );

      expect(find.text('خروجی غربی'), findsOneWidget);
      expect(find.text('GIFT-1234-ABCD'), findsOneWidget);
      expect(find.text('هدیه‌ی نشر اسب'), findsOneWidget);
    }
  });
}
