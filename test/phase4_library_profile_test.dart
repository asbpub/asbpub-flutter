import 'package:asbpub_app/core/theme/asb_theme.dart';
import 'package:asbpub_app/features/library/library_service.dart';
import 'package:asbpub_app/features/profile/profile_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('ReadingShelf serializes and deserializes cleanly', () {
    const shelf = ReadingShelf(
      id: 'shelf_1',
      name: 'محبوب‌های من',
      bookSlugs: ['exit-west', 'dont-look-behind-you'],
    );
    final roundTrip = ReadingShelf.fromJson(shelf.toJson());
    expect(roundTrip.id, 'shelf_1');
    expect(roundTrip.name, 'محبوب‌های من');
    expect(roundTrip.bookSlugs, ['exit-west', 'dont-look-behind-you']);
  });

  test('UserOrderRecord parses Supabase order join and maps Persian status', () {
    final order = UserOrderRecord.fromJson({
      'order_code': 'ASB-1024',
      'status': 'approved',
      'total_amount': 90000,
      'provider': 'bitpay',
      'created_at': '2026-12-08T12:00:00Z',
      'order_items': [
        {'content_slug': 'exit-west'},
      ],
    });

    expect(order.slug, 'exit-west');
    expect(order.statusLabel, 'پرداخت موفق');
    expect(order.totalAmount, 90000);
  });

  testWidgets('profile_shelf.svg and brand SVGs render cleanly',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AsbTheme.light(),
        home: Scaffold(
          body: Column(
            children: [
              SvgPicture.asset('assets/images/typo_part1.svg', width: 74),
              SvgPicture.asset('assets/images/icon_books_stack.svg', width: 24),
              SvgPicture.asset('assets/images/profile_shelf.svg', width: 320),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(SvgPicture), findsNWidgets(3));
  });
}
