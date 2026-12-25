import 'package:asbpub_app/core/network/api_client.dart';
import 'package:asbpub_app/core/services/app_link_handler.dart';
import 'package:asbpub_app/core/services/push_notification_service.dart';
import 'package:asbpub_app/features/profile/profile_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeApiClient extends AsbApiClient {
  final List<(String path, Object? data)> calls = [];

  @override
  Future<Map<String, dynamic>> postApi(
    String path, {
    Object? data,
    Map<String, dynamic>? queryParameters,
  }) async {
    calls.add((path, data));
    return const {'ok': true};
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const pushChannel = MethodChannel('ir.asbpub.app/push');

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pushChannel, null);
  });

  test('PushNotificationService subscribes, caches, and unsubscribes via native channel',
      () async {
    SharedPreferences.setMockInitialValues({});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pushChannel, (call) async {
      switch (call.method) {
        case 'hasPermission':
          return true;
        case 'requestPermission':
          return true;
        case 'getToken':
          return 'fcm-token-xyz-123';
        case 'consumeInitialLink':
          return null;
      }
      return null;
    });

    final fakeApi = _FakeApiClient();
    final push = PushNotificationService(
      api: fakeApi,
      supabase: null,
      channel: pushChannel,
    );

    final subRes = await push.subscribe(
      current: const NotificationPrefs(enabled: false),
    );
    expect(subRes.ok, isTrue);
    expect(subRes.message, 'از این پس اعلان‌های اسب را دریافت می‌کنید.');
    expect(fakeApi.calls.single.$1, '/push/subscribe');
    expect(fakeApi.calls.single.$2, {
      'fcm_token': 'fcm-token-xyz-123',
      'platform': 'android',
    });

    final cachedAfterOn = await push.loadCachedPrefs();
    expect(cachedAfterOn.enabled, isTrue);

    final unsubRes = await push.unsubscribe(current: cachedAfterOn);
    expect(unsubRes.ok, isTrue);
    expect(unsubRes.message, 'اعلان‌ها غیرفعال شدند.');
    expect(fakeApi.calls.last.$1, '/push/unsubscribe');
    expect(fakeApi.calls.last.$2, {'fcm_token': 'fcm-token-xyz-123'});

    final cachedAfterOff = await push.loadCachedPrefs();
    expect(cachedAfterOff.enabled, isFalse);
  });

  test('PushNotificationService returns friendly error when notification permission is denied',
      () async {
    SharedPreferences.setMockInitialValues({});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pushChannel, (call) async {
      if (call.method == 'requestPermission') return false;
      return null;
    });

    final fakeApi = _FakeApiClient();
    final push = PushNotificationService(
      api: fakeApi,
      supabase: null,
      channel: pushChannel,
    );

    final res = await push.subscribe();
    expect(res.ok, isFalse);
    expect(res.message, 'دریافت اعلان‌ها تأیید نشد.');
    expect(fakeApi.calls, isEmpty);
  });

  test('PushNotificationService routes initial and tapped notification links through AsbAppLinkHandler',
      () async {
    SharedPreferences.setMockInitialValues({});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pushChannel, (call) async {
      if (call.method == 'consumeInitialLink') {
        return 'https://www.asbpub.ir/short-story/fredric-brown/dont-look-behind-you';
      }
      return null;
    });

    final fakeApi = _FakeApiClient();
    final push = PushNotificationService(
      api: fakeApi,
      supabase: null,
      channel: pushChannel,
    );
    final tapped = <String>[];
    push.start(onNotificationLink: tapped.add);
    await Future<void>.delayed(Duration.zero);

    expect(tapped, [
      'https://www.asbpub.ir/short-story/fredric-brown/dont-look-behind-you',
    ]);
    final resolved = AsbAppLinkHandler.resolveUri(Uri.parse(tapped.single));
    expect(resolved?.routePath, '/short-story/fredric-brown/dont-look-behind-you');
    push.dispose();
  });

  test('ensureDefaultSubscribed auto-enables silently when permission granted and notifies listeners',
      () async {
    SharedPreferences.setMockInitialValues({});
    var requestCalls = 0;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pushChannel, (call) async {
      switch (call.method) {
        case 'hasPermission':
          return true;
        case 'requestPermission':
          requestCalls++;
          return true;
        case 'getToken':
          return 'fcm-default-on-token';
      }
      return null;
    });

    final fakeApi = _FakeApiClient();
    final push = PushNotificationService(
      api: fakeApi,
      supabase: null,
      channel: pushChannel,
      isSignedInOverride: () => true,
    );

    NotificationPrefs? notified;
    push.prefsListenable.addListener(() {
      notified = push.prefsListenable.value;
    });

    final res = await push.ensureDefaultSubscribed();
    expect(res?.ok, isTrue);
    expect(requestCalls, 0);
    expect(fakeApi.calls.single.$1, '/push/subscribe');
    expect(notified?.enabled, isTrue);

    // Explicit opt-out in Profile prevents subsequent auto-subscribe.
    await push.unsubscribe(current: notified);
    expect(notified?.enabled, isFalse);
    fakeApi.calls.clear();

    final afterOptOut = await push.ensureDefaultSubscribed();
    expect(afterOptOut, isNull);
    expect(fakeApi.calls, isEmpty);
  });

  test('ensureDefaultSubscribed asks native permission once when not granted and syncs prefsListenable',
      () async {
    SharedPreferences.setMockInitialValues({});
    var requestCalls = 0;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pushChannel, (call) async {
      switch (call.method) {
        case 'hasPermission':
          return false;
        case 'requestPermission':
          requestCalls++;
          return true;
        case 'getToken':
          return 'fcm-android13-token';
      }
      return null;
    });

    final fakeApi = _FakeApiClient();
    final push = PushNotificationService(
      api: fakeApi,
      supabase: null,
      channel: pushChannel,
      isSignedInOverride: () => true,
    );

    final first = await push.ensureDefaultSubscribed();
    expect(first?.ok, isTrue);
    expect(requestCalls, 1);
    expect(push.prefsListenable.value?.enabled, isTrue);
    expect(fakeApi.calls.single.$1, '/push/subscribe');

    // Does not repeat prompt on subsequent runs if permission stays ungranted or after prompt shown.
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pushChannel, (call) async {
      if (call.method == 'hasPermission') return false;
      if (call.method == 'requestPermission') {
        requestCalls++;
        return false;
      }
      return null;
    });
    final second = await push.ensureDefaultSubscribed();
    expect(second, isNull);
    expect(requestCalls, 1);
  });
}
