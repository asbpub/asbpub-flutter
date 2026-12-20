import 'package:asbpub_app/core/models/creator_model.dart';
import 'package:asbpub_app/core/models/work_summary.dart';
import 'package:asbpub_app/core/providers/catalog_providers.dart';
import 'package:asbpub_app/core/theme/asb_theme.dart';
import 'package:asbpub_app/features/auth/auth_modal.dart';
import 'package:asbpub_app/features/auth/turnstile_service.dart';
import 'package:asbpub_app/features/catalog/creators_screen.dart';
import 'package:asbpub_app/shared/widgets/asb_editorial_widgets.dart';
import 'package:asbpub_app/shared/widgets/asb_text_context_menu.dart';
import 'package:asbpub_app/shared/widgets/work_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _TestCreatorCatalogNotifier extends CatalogNotifier {
  _TestCreatorCatalogNotifier(this.stateValue);

  final CatalogState stateValue;

  @override
  CatalogState build() => stateValue;
}

void main() {
  testWidgets(
    'buildAsbTextContextMenu shows only Persian edit actions and drops Ask Bing & share',
    (tester) async {
      final ctrl = TextEditingController(text: 'یادداشت آزمایشی');
      addTearDown(ctrl.dispose);

      await tester.pumpWidget(
        MaterialApp(
          theme: AsbTheme.light(),
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(
              body: TextField(
                controller: ctrl,
                contextMenuBuilder: (ctx, state) {
                  // Verify our helper directly on mixed system/custom items.
                  return buildAsbTextContextMenu(ctx, state);
                },
              ),
            ),
          ),
        ),
      );

      final editableState =
          tester.state<EditableTextState>(find.byType(EditableText));
      editableState.updateEditingValue(
        const TextEditingValue(
          text: 'یادداشت آزمایشی',
          selection: TextSelection(baseOffset: 0, extentOffset: 7),
        ),
      );

      // Build widget directly via Builder injecting custom system-like items.
      await tester.pumpWidget(
        MaterialApp(
          theme: AsbTheme.dark(),
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(
              body: Builder(
                builder: (ctx) => _FakeEditableMenuHost(
                  controller: ctrl,
                  builder: buildAsbTextContextMenu,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.byKey(const ValueKey<String>('asb_text_context_menu')), findsOneWidget);
      expect(find.text('برش'), findsOneWidget);
      expect(find.text('کپی'), findsOneWidget);
      expect(find.text('چسباندن'), findsOneWidget);
      expect(find.text('انتخاب همه'), findsOneWidget);
      expect(find.text('Ask Bing'), findsNothing);
      expect(find.text('هم‌رسانی کردن'), findsNothing);
    },
  );

  testWidgets(
    'CreatorProfileScreen renders share button and copies canonical creator URL',
    (tester) async {
      String? copiedText;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          final args = call.arguments as Map?;
          copiedText = args?['text']?.toString();
          return null;
        }
        return null;
      });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, null);
      });

      const creator = CreatorModel(
        name: 'دنیل اف. گالویه',
        slug: 'daniel-f-galouye',
        image: '',
        roles: ['نویسنده'],
        socials: {},
        bioHtml: '<p>نویسنده‌ی علمی‌تخیلی.</p>',
        authoredWorks: [],
        translatedWorks: [],
        editedWorks: [],
        designedWorks: [],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            catalogProvider.overrideWith(
              () => _TestCreatorCatalogNotifier(
                const CatalogState(creators: [creator]),
              ),
            ),
          ],
          child: MaterialApp(
            theme: AsbTheme.light(),
            home: const Directionality(
              textDirection: TextDirection.rtl,
              child: CreatorProfileScreen(creatorSlug: 'daniel-f-galouye'),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      final shareBtn = find.byKey(const ValueKey<String>('creator_share_btn'));
      expect(shareBtn, findsOneWidget);

      await tester.tap(shareBtn);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      expect(find.text('صفحه‌ی دنیل اف. گالویه در نشر اسب'), findsOneWidget);
      expect(find.textContaining('—'), findsNothing);
      expect(find.text('اشتراک‌گذاری در برنامه‌ها'), findsOneWidget);
      expect(find.text('کپی پیوند'), findsOneWidget);

      await tester.tap(find.text('کپی پیوند'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      expect(
        copiedText,
        'https://www.asbpub.org/creators/daniel-f-galouye',
      );
      expect(find.text('پیوند صفحه‌ی پدیدآورنده کپی شد.'), findsOneWidget);
    },
  );

  testWidgets(
    'AsbAuthModalBox prepares with allowInteractive=true and retries Turnstile with hardReload=true',
    (tester) async {
      const channel = MethodChannel('ir.asbpub.app/turnstile');
      const codec = StandardMethodCodec();
      final recorded = <({String method, Map<dynamic, dynamic>? args})>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        recorded.add((
          method: call.method,
          args: call.arguments is Map ? call.arguments as Map : null,
        ));
        return true;
      });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, null);
      });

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
      await tester.pump(const Duration(milliseconds: 50));

      final prepares =
          recorded.where((c) => c.method == 'prepare').toList(growable: false);
      expect(prepares, isNotEmpty);
      expect(prepares.last.args?['allowInteractive'], isTrue);

      await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .handlePlatformMessage(
        channel.name,
        codec.encodeMethodCall(
          const MethodCall('onError', {'code': 'SCRIPT_LOAD_FAILED'}),
        ),
        (_) {},
      );
      await tester.pump();

      expect(find.text(kTurnstileFailedMsg), findsOneWidget);
      final retryBtn =
          find.byKey(const ValueKey<String>('auth_turnstile_retry_btn'));
      expect(retryBtn, findsOneWidget);

      await tester.ensureVisible(retryBtn);
      await tester.tap(retryBtn);
      await tester.pump();

      final resets =
          recorded.where((c) => c.method == 'reset').toList(growable: false);
      expect(resets, isNotEmpty);
      expect(resets.last.args?['hardReload'], isTrue);
      expect(resets.last.args?['allowInteractive'], isTrue);

      // Drain 10s/45s timers cleanly.
      await tester.pump(kTurnstileFailWait);
    },
  );

  testWidgets(
    'Ownership pill shows خریده‌اید strictly for purchase and دسترسی فعال for gift, creator, admin, and guest',
    (tester) async {
      expect(asbOwnedPillLabel('purchase'), 'خریده‌اید');
      expect(asbOwnedPillLabel('gift'), 'دسترسی فعال');
      expect(asbOwnedPillLabel('creator'), 'دسترسی فعال');
      expect(asbOwnedPillLabel('admin'), 'دسترسی فعال');
      expect(asbOwnedPillLabel('guest'), 'دسترسی فعال');
      expect(asbOwnedPillLabel('other'), 'دسترسی فعال');
      expect(asbOwnedPillLabel(null), 'دسترسی فعال');

      const paidWork = WorkSummary(
        bookId: 'w1',
        slug: 'paid-story',
        title: 'داستان فروشی',
        author: 'نویسنده',
        translator: '',
        url: '/work/paid-story',
        key: 'w1',
        cover: '',
        category: 'short-story',
        isPremium: true,
        price: 50000,
        isReaderEnabled: true,
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AsbTheme.light(),
          home: const Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(
              body: Column(
                children: [
                  AsbAccessPill(
                    work: paidWork,
                    isUnlocked: true,
                    accessType: 'purchase',
                  ),
                  AsbAccessPill(
                    work: paidWork,
                    isUnlocked: true,
                    accessType: 'gift',
                  ),
                  AsbAccessPill(
                    work: paidWork,
                    isUnlocked: true,
                    accessType: 'creator',
                  ),
                  AsbAccessPill(
                    work: paidWork,
                    isUnlocked: true,
                    accessType: 'admin',
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('خریده‌اید'), findsOneWidget);
      expect(find.text('دسترسی فعال'), findsNWidgets(3));
      expect(find.text('هدیه'), findsNothing);
      expect(find.text('اثر شما'), findsNothing);
    },
  );

  testWidgets(
    'WorkCard with titleMaxLines=1 and reserveAuthorLine keeps tight pill layout without em-dash',
    (tester) async {
      const longTitleWork = WorkSummary(
        bookId: 'w3',
        slug: 'long-title',
        title: 'پسرک عجیب چکش‌به‌دست و قصه‌ی طولانی برای آزمایش تک‌خطی بودن',
        author: '',
        translator: '',
        url: '/work/long-title',
        key: 'w3',
        cover: '',
        category: 'flash-fiction',
        isPremium: false,
        price: 0,
        isReaderEnabled: true,
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AsbTheme.dark(),
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(
              body: SizedBox(
                width: 144,
                child: WorkCard(
                  work: longTitleWork,
                  width: 144,
                  titleMaxLines: 1,
                  reserveAuthorLine: true,
                  onTap: () {},
                ),
              ),
            ),
          ),
        ),
      );

      final titleText = tester.widget<Text>(find.text(longTitleWork.title));
      expect(titleText.maxLines, 1);
      expect(titleText.overflow, TextOverflow.ellipsis);
      expect(find.text('رایگان بخوانید'), findsOneWidget);
    },
  );
}

class _FakeEditableMenuHost extends StatefulWidget {
  const _FakeEditableMenuHost({
    required this.controller,
    required this.builder,
  });

  final TextEditingController controller;
  final Widget Function(BuildContext, EditableTextState) builder;

  @override
  State<_FakeEditableMenuHost> createState() => _FakeEditableMenuHostState();
}

class _FakeEditableMenuHostState extends State<_FakeEditableMenuHost> {
  final GlobalKey<EditableTextState> _editKey = GlobalKey<EditableTextState>();
  final FocusNode _focus = FocusNode();

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        EditableText(
          key: _editKey,
          controller: widget.controller,
          focusNode: _focus,
          style: const TextStyle(color: Colors.white),
          cursorColor: Colors.amber,
          backgroundCursorColor: Colors.grey,
        ),
        Builder(
          builder: (ctx) {
            final fake = _FakeEditableTextState(widget.controller);
            return widget.builder(ctx, fake);
          },
        ),
      ],
    );
  }
}

class _FakeEditableTextState extends EditableTextState {
  _FakeEditableTextState(this._ctrl);

  final TextEditingController _ctrl;

  @override
  TextEditingValue get textEditingValue => _ctrl.value;

  @override
  TextSelectionToolbarAnchors get contextMenuAnchors =>
      const TextSelectionToolbarAnchors(
        primaryAnchor: Offset(200, 200),
        secondaryAnchor: Offset(200, 240),
      );

  @override
  List<ContextMenuButtonItem> get contextMenuButtonItems => [
        ContextMenuButtonItem(type: ContextMenuButtonType.cut, onPressed: () {}),
        ContextMenuButtonItem(type: ContextMenuButtonType.copy, onPressed: () {}),
        ContextMenuButtonItem(type: ContextMenuButtonType.paste, onPressed: () {}),
        ContextMenuButtonItem(
          type: ContextMenuButtonType.selectAll,
          onPressed: () {},
        ),
        ContextMenuButtonItem(
          type: ContextMenuButtonType.share,
          onPressed: () {},
        ),
        ContextMenuButtonItem(
          type: ContextMenuButtonType.custom,
          label: 'Ask Bing',
          onPressed: () {},
        ),
      ];
}
