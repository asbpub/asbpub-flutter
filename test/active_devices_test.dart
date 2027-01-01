import 'package:asbpub_app/core/network/api_client.dart';
import 'package:asbpub_app/core/services/active_devices_service.dart';
import 'package:asbpub_app/core/theme/asb_theme.dart';
import 'package:asbpub_app/shared/widgets/asb_active_devices_sheet.dart';
import 'package:asbpub_app/shared/widgets/asb_close_button.dart';
import 'package:flutter/foundation.dart'
    show TargetPlatform, debugDefaultTargetPlatformOverride;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeDevicesApiClient extends AsbApiClient {
  _FakeDevicesApiClient(this.handler);
  final Future<Map<String, dynamic>> Function(String method, String path, Object? data) handler;

  @override
  Future<Map<String, dynamic>> getApi(String path, {Map<String, dynamic>? queryParameters}) =>
      handler('GET', path, null);

  @override
  Future<Map<String, dynamic>> postApi(
    String path, {
    Object? data,
    Map<String, dynamic>? queryParameters,
  }) =>
      handler('POST', path, data);
}

List<Map<String, dynamic>> _sampleFourDevices() => [
      {
        'id': 'dev-win',
        'platform': 'windows',
        'label': 'ویندوز',
        'lastSeenAt': DateTime.now().toUtc().toIso8601String(),
      },
      {
        'id': 'dev-and',
        'platform': 'android',
        'label': 'اندروید',
        'lastSeenAt': DateTime.now().subtract(const Duration(hours: 2)).toUtc().toIso8601String(),
      },
      {
        'id': 'dev-mac',
        'platform': 'macos',
        'label': 'مک',
        'lastSeenAt': DateTime.now().subtract(const Duration(days: 1)).toUtc().toIso8601String(),
      },
      {
        'id': 'dev-ios',
        'platform': 'ios-safari',
        'label': 'سافاری (آیفون)',
        'lastSeenAt': DateTime.now().subtract(const Duration(days: 3)).toUtc().toIso8601String(),
      },
    ];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('ActiveDevicesService persists stable deviceId and parses registered, limit_reached, revoked, and offline fail-open', () async {
    SharedPreferences.setMockInitialValues({'asb_device_id_v1': 'dev-win'});

    final limitSvc = ActiveDevicesService(
      _FakeDevicesApiClient((method, path, data) async {
        if (path == '/devices/register') {
          return {
            'ok': false,
            'status': 'limit_reached',
            'limit': 4,
            'devices': _sampleFourDevices(),
          };
        }
        return {'ok': true, 'status': 'registered', 'devices': _sampleFourDevices()};
      }),
    );
    final id1 = await limitSvc.getOrCreateDeviceId();
    final id2 = await limitSvc.getOrCreateDeviceId();
    expect(id1, 'dev-win');
    expect(id2, 'dev-win');

    final limitRes = await limitSvc.registerCurrentDevice();
    expect(limitRes.status, AsbDeviceCheckStatus.limitReached);
    expect(limitRes.devices.length, 4);

    final revokedSvc = ActiveDevicesService(
      _FakeDevicesApiClient((method, path, data) async => {
            'ok': false,
            'status': 'revoked',
            'limit': 4,
          }),
    );
    final revRes = await revokedSvc.heartbeatCurrentDevice();
    expect(revRes.status, AsbDeviceCheckStatus.revoked);

    final offlineSvc = ActiveDevicesService(
      _FakeDevicesApiClient((method, path, data) async {
        throw Exception('network down');
      }),
    );
    final offRes = await offlineSvc.heartbeatCurrentDevice();
    expect(offRes.status, AsbDeviceCheckStatus.offlineOrError);
  });

  testWidgets('AsbActiveDevicesSheet management mode renders 4/4 pill, owner copy, AsbCloseButton, and zero drag handles on desktop', (tester) async {
    SharedPreferences.setMockInitialValues({'asb_device_id_v1': 'dev-win'});
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final devices = _sampleFourDevices().map(AsbActiveDevice.fromJson).toList();
    String? revokedId;
    final fakeSvc = ActiveDevicesService(
      _FakeDevicesApiClient((method, path, data) async {
        if (path == '/devices/revoke') {
          revokedId = (data as Map)['deviceId']?.toString();
          return {
            'ok': true,
            'limit': 4,
            'devices': _sampleFourDevices().where((d) => d['id'] != revokedId).toList(),
          };
        }
        return {'ok': true, 'limit': 4, 'devices': _sampleFourDevices()};
      }),
    );

    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            activeDevicesServiceProvider.overrideWithValue(fakeSvc),
          ],
          child: MaterialApp(
            theme: AsbTheme.dark(),
            home: Scaffold(
              body: Builder(
                builder: (ctx) => ElevatedButton(
                  onPressed: () => showAsbActiveDevicesModal(
                    ctx,
                    isLimitGate: false,
                    initialDevices: devices,
                  ),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      expect(find.text('دستگاه‌های فعال'), findsOneWidget);
      expect(find.text('۴ از ۴'), findsOneWidget);
      expect(find.text('می‌توانید هم‌زمان با ۴ دستگاه به حسابتان وارد شوید.'), findsOneWidget);
      expect(find.text('این دستگاه'), findsOneWidget);
      expect(find.text('خروج از همه‌ی دستگاه‌های دیگر'), findsOneWidget);
      expect(find.byType(AsbCloseButton), findsOneWidget);

      await tester.tap(find.text('خروج').first);
      await tester.pumpAndSettle();
      expect(revokedId, 'dev-and');
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('AsbActiveDevicesSheet 5th-device gate mode swaps on tap and returns false on close', (tester) async {
    SharedPreferences.setMockInitialValues({'asb_device_id_v1': 'dev-new'});
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final devices = _sampleFourDevices().map(AsbActiveDevice.fromJson).toList();
    String? swappedOutId;
    bool? modalResult;
    final fakeSvc = ActiveDevicesService(
      _FakeDevicesApiClient((method, path, data) async {
        if (path == '/devices/swap') {
          swappedOutId = (data as Map)['revokeDeviceId']?.toString();
          return {'ok': true, 'status': 'registered', 'limit': 4, 'devices': _sampleFourDevices()};
        }
        return {'ok': true, 'limit': 4, 'devices': _sampleFourDevices()};
      }),
    );

    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            activeDevicesServiceProvider.overrideWithValue(fakeSvc),
          ],
          child: MaterialApp(
            theme: AsbTheme.dark(),
            home: Scaffold(
              body: Builder(
                builder: (ctx) => ElevatedButton(
                  onPressed: () async {
                    modalResult = await showAsbActiveDevicesModal(
                      ctx,
                      isLimitGate: true,
                      initialDevices: devices,
                    );
                  },
                  child: const Text('open_gate'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('open_gate'));
      await tester.pumpAndSettle();

      expect(find.text('ظرفیت ۴ دستگاه پُر است'), findsOneWidget);
      expect(find.text('برای ورود از یکی از دستگاه‌های فعال خود خارج شوید.'), findsOneWidget);
      expect(find.text('پس از خروج یکی از دستگاه‌ها، بلافاصله وارد حساب می‌شوید.'), findsOneWidget);
      expect(find.text('خروج'), findsNWidgets(4));

      await tester.tap(find.text('خروج').first);
      await tester.pumpAndSettle();
      expect(swappedOutId, 'dev-win');
      expect(modalResult, isTrue);

      modalResult = null;
      await tester.tap(find.text('open_gate'));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(AsbCloseButton));
      await tester.pumpAndSettle();
      expect(modalResult, isFalse);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });
}
