import 'package:asbpub_app/features/reader/reader_models.dart';
import 'package:asbpub_app/features/reader/reader_overlays.dart';
import 'package:asbpub_app/features/reader/reader_screen.dart';
import 'package:asbpub_app/features/reader/reader_settings_provider.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('readerHeadingFontSize scales proportionally above body text', () {
    const bodySizes = [14.0, 18.4, 22.0, 26.0, 32.0];
    double? prevH2;
    for (final body in bodySizes) {
      final h2 = readerHeadingFontSize(ReaderBlockType.heading2, body);
      final h3 = readerHeadingFontSize(ReaderBlockType.heading3, body);
      final h4 = readerHeadingFontSize(ReaderBlockType.heading4, body);

      expect(h2, greaterThan(h3));
      expect(h3, greaterThan(h4));
      expect(h4, greaterThan(body));
      if (prevH2 != null) {
        expect(h2, greaterThan(prevH2));
      }
      prevH2 = h2;
    }
  });

  testWidgets(
      'ReaderCtrlZoomBlockScrollPhysics blocks wheel scroll while Ctrl is held',
      (tester) async {
    var ctrlHeld = true;
    var listenerSignals = 0;
    final controller = ScrollController();
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Listener(
            behavior: HitTestBehavior.translucent,
            onPointerSignal: (event) {
              if (event is PointerScrollEvent) {
                listenerSignals += 1;
              }
            },
            child: ListView.builder(
              controller: controller,
              physics: ReaderCtrlZoomBlockScrollPhysics(
                isCtrlZoomHeld: () => ctrlHeld,
              ),
              itemCount: 40,
              itemBuilder: (_, i) => SizedBox(
                height: 60,
                child: Text('Line $i'),
              ),
            ),
          ),
        ),
      ),
    );

    final center = tester.getCenter(find.byType(ListView));
    await tester.sendEventToBinding(
      PointerScrollEvent(
        position: center,
        scrollDelta: const Offset(0, 120),
      ),
    );
    await tester.pumpAndSettle();

    expect(listenerSignals, 1);
    expect(controller.offset, 0.0);

    ctrlHeld = false;
    await tester.sendEventToBinding(
      PointerScrollEvent(
        position: center,
        scrollDelta: const Offset(0, 120),
      ),
    );
    await tester.pumpAndSettle();

    expect(listenerSignals, 2);
    expect(controller.offset, greaterThan(0.0));
  });

  testWidgets(
      'ReaderSettingsSheet renders desktop close button that dismisses modal',
      (tester) async {
    var closed = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                await showDialog<void>(
                  context: context,
                  builder: (_) => Dialog(
                    backgroundColor: Colors.transparent,
                    child: ReaderSettingsSheet(
                      settings: const ReaderSettings(),
                      onTheme: (_) {},
                      onFont: (_) {},
                      onDecreaseFont: () {},
                      onIncreaseFont: () {},
                      onLineHeight: (_) {},
                    ),
                  ),
                );
                closed = true;
              },
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(find.text('تنظیمات مطالعه'), findsOneWidget);
    final closeBtn = find.byTooltip('بستن');
    expect(closeBtn, findsOneWidget);

    await tester.tap(closeBtn);
    await tester.pumpAndSettle();

    expect(closed, isTrue);
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));
}
