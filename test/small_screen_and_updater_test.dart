import 'dart:async';

import 'package:asbpub_app/core/network/api_client.dart';
import 'package:asbpub_app/core/services/update_service.dart';
import 'package:asbpub_app/core/theme/asb_theme.dart';
import 'package:asbpub_app/shared/widgets/asb_update_progress_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeUpdateService extends UpdateService {
  _FakeUpdateService() : super(AsbApiClient());

  final StreamController<Map<String, dynamic>> progressController =
      StreamController<Map<String, dynamic>>.broadcast();
  Completer<({bool cancelled, String? error})>? installCompleter;
  bool cancelCalled = false;

  @override
  Stream<Map<String, dynamic>> watchDownloadProgress() =>
      progressController.stream;

  @override
  Future<({bool cancelled, String? error})> installUpdate(AppUpdateInfo info) {
    final c = Completer<({bool cancelled, String? error})>();
    installCompleter = c;
    return c.future;
  }

  @override
  Future<void> cancelUpdate() async {
    cancelCalled = true;
    progressController.add(const {'stage': 'cancelled'});
    if (installCompleter != null && !installCompleter!.isCompleted) {
      installCompleter!.complete((cancelled: true, error: null));
    }
  }
}

void main() {
  testWidgets(
      'AsbUpdateProgressBarContent renders cleanly at 360x640 with large textScale',
      (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    const sampleInfo = AppUpdateInfo(
      versionCode: 99,
      versionName: '0.8',
      downloadUrl: 'https://www.asbpub.ir/download/asbpub.apk',
    );

    Widget wrap(AsbUpdateDownloadState state) {
      return MaterialApp(
        theme: AsbTheme.light(),
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: MediaQuery(
            data: const MediaQueryData(
              size: Size(360, 640),
              textScaler: TextScaler.linear(1.4),
            ),
            child: Scaffold(
              body: Align(
                alignment: Alignment.bottomCenter,
                child: AsbUpdateProgressBarContent(
                  state: state,
                  onCancel: () {},
                  onRetry: () {},
                  onDismiss: () {},
                ),
              ),
            ),
          ),
        ),
      );
    }

    await tester.pumpWidget(
      wrap(
        const AsbUpdateDownloadState(
          phase: AsbUpdatePhase.downloading,
          progress: 0.41,
          receivedBytes: 14889779,
          totalBytes: 36175872,
          versionName: '0.8',
          info: sampleInfo,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('در حال دریافت نسخه‌ی ۰.۸…'), findsOneWidget);
    expect(find.text('۴۱٪'), findsOneWidget);
    expect(find.text('۱۴ از ۳۵ مگابایت'), findsOneWidget);

    await tester.pumpWidget(
      wrap(
        const AsbUpdateDownloadState(
          phase: AsbUpdatePhase.verifying,
          progress: 1.0,
          receivedBytes: 36175872,
          totalBytes: 36175872,
          versionName: '0.8',
          info: sampleInfo,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('در حال بررسی اصالت فایل…'), findsOneWidget);

    await tester.pumpWidget(
      wrap(
        const AsbUpdateDownloadState(
          phase: AsbUpdatePhase.error,
          versionName: '0.8',
          info: sampleInfo,
          errorMessage: 'خطا در دریافت فایل به‌روزرسانی',
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('تلاش دوباره'), findsOneWidget);
  });

  test('AsbUpdateDownloadController tracks progress, cancel, and dismiss',
      () async {
    final service = _FakeUpdateService();
    addTearDown(() async {
      await service.progressController.close();
    });
    final controller = AsbUpdateDownloadController(service);
    addTearDown(controller.dispose);

    const info = AppUpdateInfo(
      versionCode: 99,
      versionName: '0.8',
      downloadUrl: 'https://www.asbpub.ir/download/asbpub.apk',
    );

    final startFuture = controller.startUpdate(info);
    expect(controller.state.phase, AsbUpdatePhase.downloading);

    service.progressController.add({
      'stage': 'downloading',
      'receivedBytes': 5000000,
      'totalBytes': 10000000,
      'progress': 0.5,
    });
    await Future<void>.delayed(Duration.zero);
    expect(controller.state.progress, 0.5);
    expect(controller.state.receivedBytes, 5000000);

    await controller.cancelUpdate();
    await startFuture;
    expect(service.cancelCalled, isTrue);
    expect(controller.state.phase, AsbUpdatePhase.idle);

    final errorService = _FakeUpdateService();
    addTearDown(() async {
      await errorService.progressController.close();
    });
    final errController = AsbUpdateDownloadController(errorService);
    addTearDown(errController.dispose);

    final failFuture = errController.startUpdate(info);
    errorService.installCompleter!
        .complete((cancelled: false, error: 'NETWORK_ERROR'));
    await failFuture;
    expect(errController.state.phase, AsbUpdatePhase.error);
    expect(errController.state.errorMessage, 'NETWORK_ERROR');

    errController.dismiss();
    expect(errController.state.phase, AsbUpdatePhase.idle);
  });
}
