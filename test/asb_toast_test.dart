import 'package:asbpub_app/core/theme/asb_theme.dart';
import 'package:asbpub_app/core/theme/asb_tokens.dart';
import 'package:asbpub_app/shared/widgets/asb_toast.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _wrapToastHost({
  required VoidCallback Function(BuildContext ctx) onTapBuilder,
}) {
  return MaterialApp(
    theme: AsbTheme.light(),
    home: Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        body: Builder(
          builder: (ctx) => Center(
            child: ElevatedButton(
              onPressed: onTapBuilder(ctx),
              child: const Text('trigger'),
            ),
          ),
        ),
      ),
    ),
  );
}

void main() {
  testWidgets(
    'short toast pill hugs text width, centers text, and sits centered horizontally',
    (tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        _wrapToastHost(
          onTapBuilder: (ctx) =>
              () => showAsbToast(ctx, 'کپی شد.'),
        ),
      );

      await tester.tap(find.text('trigger'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      final pillFinder = find.byKey(const ValueKey('asb_toast_pill'));
      expect(pillFinder, findsOneWidget);

      final pillRect = tester.getRect(pillFinder);
      expect(pillRect.width, lessThan(220));
      expect((pillRect.center.dx - 206.0).abs(), lessThan(1.0));

      // Longer single-line toast also hugs its own text below full viewport cap (380).
      await tester.pumpWidget(
        _wrapToastHost(
          onTapBuilder: (ctx) =>
              () => showAsbToast(ctx, 'در مطالعه‌شده‌ها ثبت شد.'),
        ),
      );
      await tester.tap(find.text('trigger'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      final mediumRect = tester.getRect(pillFinder);
      expect(mediumRect.width, greaterThan(pillRect.width));
      expect(mediumRect.width, lessThan(360));
      expect((mediumRect.center.dx - 206.0).abs(), lessThan(1.0));

      final textWidget = tester.widget<Text>(
        find.descendant(of: pillFinder, matching: find.byType(Text)),
      );
      expect(textWidget.textAlign, TextAlign.center);
    },
  );

  testWidgets(
    'long toast wraps within viewport cap, stays centered, and keeps center alignment',
    (tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      const longMsg =
          'این یک پیام آزمایشی بسیار طولانی برای بررسی شکستن خط و میان‌چین ماندن کادر پیام در صفحه‌نمایش گوشی است.';

      await tester.pumpWidget(
        _wrapToastHost(
          onTapBuilder: (ctx) => () => showAsbToast(ctx, longMsg),
        ),
      );

      await tester.tap(find.text('trigger'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      final pillFinder = find.byKey(const ValueKey('asb_toast_pill'));
      expect(pillFinder, findsOneWidget);

      final pillRect = tester.getRect(pillFinder);
      expect(pillRect.width, lessThanOrEqualTo(380.1));
      expect(pillRect.width, lessThanOrEqualTo(420.0));
      expect((pillRect.center.dx - 206.0).abs(), lessThan(1.0));

      final textWidget = tester.widget<Text>(
        find.descendant(of: pillFinder, matching: find.byType(Text)),
      );
      expect(textWidget.textAlign, TextAlign.center);
    },
  );

  testWidgets('error toast uses AsbColors.highlightRed fill', (tester) async {
    await tester.pumpWidget(
      _wrapToastHost(
        onTapBuilder: (ctx) =>
            () => showAsbToast(ctx, 'خطا در پرداخت.', isError: true),
      ),
    );

    await tester.tap(find.text('trigger'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    final box = tester.widget<DecoratedBox>(
      find.byKey(const ValueKey('asb_toast_pill')),
    );
    final decoration = box.decoration as BoxDecoration;
    expect(decoration.color, AsbColors.highlightRed);
  });
}
