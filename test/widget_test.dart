import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:asbpub_app/core/theme/asb_theme.dart';
import 'package:asbpub_app/core/theme/asb_tokens.dart';
import 'package:asbpub_app/main.dart';

void main() {
  test('AsbTheme exposes exact site light, dark, and sepia tokens', () {
    final light = AsbTheme.light();
    final dark = AsbTheme.dark();

    expect(light.scaffoldBackgroundColor, const Color(0xFFF3EFE3));
    expect(dark.scaffoldBackgroundColor, const Color(0xFF121212));
    expect(light.extension<AsbPalette>()?.surface, const Color(0xFFFBF8F0));
    expect(dark.extension<AsbPalette>()?.surface, const Color(0xFF1E1E1E));
    expect(AsbPalette.sepia.body, const Color(0xFFEAE1C9));
    expect(AsbColors.ochre, const Color(0xFFD49A00));
  });

  testWidgets('AsbpubApp renders Persian RTL shell cleanly', (tester) async {
    await tester.pumpWidget(const AsbpubApp());
    await tester.pumpAndSettle();

    expect(find.text('نشر اسب'), findsOneWidget);
    expect(find.text('سر در پی افق‌ها'), findsOneWidget);
    expect(
      Directionality.of(tester.element(find.text('نشر اسب'))),
      TextDirection.rtl,
    );
  });
}
