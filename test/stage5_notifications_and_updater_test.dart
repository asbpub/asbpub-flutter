import 'package:asbpub_app/core/network/api_client.dart';
import 'package:asbpub_app/core/services/app_link_handler.dart';
import 'package:asbpub_app/core/services/push_notification_service.dart';
import 'package:asbpub_app/core/services/update_service.dart';
import 'package:asbpub_app/core/theme/asb_theme.dart';
import 'package:asbpub_app/shared/widgets/asb_desktop_update_card.dart';
import 'package:asbpub_app/shared/widgets/asb_notifications_inbox.dart';
import 'package:flutter/foundation.dart'
    show TargetPlatform, debugDefaultTargetPlatformOverride;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeApiClient extends AsbApiClient {
  _FakeApiClient({
    required this.notificationsRes,
    required this.myCommentsRes,
  });

  final Map<String, dynamic> notificationsRes;
  final Map<String, dynamic> myCommentsRes;
  Map<String, dynamic>? lastNotifQuery;

  @override
  Future<Map<String, dynamic>> getApi(
    String path, {
    Map<String, dynamic>? queryParameters,
  }) async {
    if (path == '/notifications') {
      lastNotifQuery = queryParameters;
      return notificationsRes;
    }
    if (path == '/my/comments') {
      return myCommentsRes;
    }
    return const {};
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('AsbAppLinkHandler preserves #comments and ?section=comments on work links', () {
    expect(
      AsbAppLinkHandler.resolveUri(
        Uri.parse('https://www.asbpub.org/short-story/kurt-vonnegut/epicac#comments'),
      )?.routePath,
      '/short-story/kurt-vonnegut/epicac?section=comments',
    );
    expect(
      AsbAppLinkHandler.resolveUri(
        Uri.parse('https://www.asbpub.org/work/epicac#comments'),
      )?.routePath,
      '/work/epicac?section=comments',
    );
    expect(
      AsbAppLinkHandler.resolveUri(
        Uri.parse('https://www.asbpub.org/short-story/kurt-vonnegut/epicac?section=comments'),
      )?.routePath,
      '/short-story/kurt-vonnegut/epicac?section=comments',
    );
  });

  test('asbNotifKindLabel distinguishes comment approval from comment reply while preserving default', () {
    expect(asbNotifKindLabel('comments', ''), 'پاسخ دیدگاه');
    expect(asbNotifKindLabel('comments', '', title: 'دیدگاه شما ثبت شد.'), 'تأیید دیدگاه');
    expect(asbNotifKindLabel('comments', '', title: 'کاربری به دیدگاه شما پاسخ داده‌است.'), 'پاسخ دیدگاه');
  });

  test(
    'PushNotificationService desktop poller resolves /my/comments item.url with #comments, passes ?platform to /notifications, and notifies onInboxDirty',
    () async {
      const channel = MethodChannel('ir.asbpub.app/push');
      final shownNotifs = <Map<String, dynamic>>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'showLocalNotification') {
          shownNotifs.add(Map<String, dynamic>.from(call.arguments as Map));
          return true;
        }
        return null;
      });
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      try {
        SharedPreferences.setMockInitialValues({
          'asb_desktop_notif_enabled': true,
          'asb_desktop_seen_reply_count': 0,
          'asb_desktop_seen_inbox_id': 'u-old',
        });

        final fakeApi = _FakeApiClient(
          notificationsRes: {
            'items': [
              {'id': 'u-old', 'kind': 'news', 'read': true},
            ],
          },
          myCommentsRes: {
            'data': [
              {
                'url': '/short-story/kurt-vonnegut/epicac/',
                'reply_count': 1,
              },
              {
                'url': '/short-story/other/older-story/',
                'reply_count': 1,
              },
            ],
          },
        );
        var inboxDirtyCalls = 0;
        final svc = PushNotificationService(
          api: fakeApi,
          supabase: null,
          channel: channel,
          isSignedInOverride: () => true,
        );
        svc.start(
          onNotificationLink: (_) {},
          onInboxDirty: () => inboxDirtyCalls++,
        );

        await svc.checkDesktopNotificationsNow();

        expect(fakeApi.lastNotifQuery?['platform'], 'windows');
        expect(shownNotifs.length, 1);
        expect(
          shownNotifs.single['link'],
          '/short-story/kurt-vonnegut/epicac/#comments',
        );
        expect(inboxDirtyCalls, 1);
        svc.dispose();
      } finally {
        debugDefaultTargetPlatformOverride = null;
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, null);
      }
    },
  );

  test(
    'PushNotificationService deduplicates when both /notifications and /my/comments report a new comment event',
    () async {
      const channel = MethodChannel('ir.asbpub.app/push');
      final shownNotifs = <Map<String, dynamic>>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'showLocalNotification') {
          shownNotifs.add(Map<String, dynamic>.from(call.arguments as Map));
          return true;
        }
        return null;
      });
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      try {
        SharedPreferences.setMockInitialValues({
          'asb_desktop_notif_enabled': true,
          'asb_desktop_seen_reply_count': 0,
          'asb_desktop_seen_inbox_id': 'u-old',
        });

        final fakeApi = _FakeApiClient(
          notificationsRes: {
            'items': [
              {
                'id': 'u-new',
                'kind': 'comments',
                'title': 'کاربری به دیدگاه شما پاسخ داده‌است.',
                'body': 'اپیکاک',
                'link': 'https://www.asbpub.org/short-story/kurt-vonnegut/epicac#comments',
                'read': false,
              },
            ],
          },
          myCommentsRes: {
            'data': [
              {
                'url': '/short-story/kurt-vonnegut/epicac/',
                'reply_count': 1,
              },
            ],
          },
        );
        var inboxDirtyCalls = 0;
        final svc = PushNotificationService(
          api: fakeApi,
          supabase: null,
          channel: channel,
          isSignedInOverride: () => true,
        );
        svc.start(
          onNotificationLink: (_) {},
          onInboxDirty: () => inboxDirtyCalls++,
        );

        await svc.checkDesktopNotificationsNow();

        expect(shownNotifs.length, 1);
        expect(
          shownNotifs.single['link'],
          'https://www.asbpub.org/short-story/kurt-vonnegut/epicac#comments',
        );
        expect(inboxDirtyCalls, greaterThanOrEqualTo(1));
        svc.dispose();
      } finally {
        debugDefaultTargetPlatformOverride = null;
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, null);
      }
    },
  );

  testWidgets(
    'AsbDesktopUpdateCardContent uses PositionedDirectional for indeterminate bar & shimmer and linear TweenAnimationBuilder with begin 0.0',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AsbTheme.dark(),
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(
              body: Center(
                child: AsbDesktopUpdateCardContent(
                  state: const AsbUpdateDownloadState(
                    phase: AsbUpdatePhase.downloading,
                    progress: null,
                    versionName: '0.2.28',
                  ),
                  onCancel: () {},
                  onRetry: () {},
                  onOpenBrowser: () {},
                  onReopen: null,
                  onDismiss: () {},
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(
        find.descendant(
          of: find.byType(AsbDesktopUpdateCardContent),
          matching: find.byType(PositionedDirectional),
        ),
        findsOneWidget,
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AsbTheme.dark(),
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(
              body: Center(
                child: AsbDesktopUpdateCardContent(
                  state: const AsbUpdateDownloadState(
                    phase: AsbUpdatePhase.downloading,
                    progress: 0.5,
                    receivedBytes: 5 * 1024 * 1024,
                    totalBytes: 10 * 1024 * 1024,
                    versionName: '0.2.28',
                  ),
                  onCancel: () {},
                  onRetry: () {},
                  onOpenBrowser: () {},
                  onReopen: null,
                  onDismiss: () {},
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      final tweenBuilder = tester.widget<TweenAnimationBuilder<double>>(
        find.descendant(
          of: find.byType(AsbDesktopUpdateCardContent),
          matching: find.byType(TweenAnimationBuilder<double>),
        ),
      );
      expect(tweenBuilder.curve, Curves.linear);
      expect(tweenBuilder.tween.begin, 0.0);
      expect(
        find.descendant(
          of: find.byType(AsbDesktopUpdateCardContent),
          matching: find.byType(PositionedDirectional),
        ),
        findsOneWidget,
      );
    },
  );
}
