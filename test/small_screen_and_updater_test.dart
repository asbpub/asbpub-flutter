import 'dart:async';
import 'dart:io';

import 'package:asbpub_app/core/network/api_client.dart';
import 'package:asbpub_app/core/services/update_service.dart';
import 'package:asbpub_app/core/theme/asb_theme.dart';
import 'package:asbpub_app/core/theme/asb_tokens.dart';
import 'package:asbpub_app/features/shell/main_shell.dart';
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

  testWidgets(
      'AsbRaisedHorseCircle renders update progress ring across phases cleanly on 360x640 with 1.45x textScale',
      (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    const sampleInfo = AppUpdateInfo(
      versionCode: 99,
      versionName: '1.0',
      downloadUrl: 'https://www.asbpub.ir/download/asbpub-1.0.apk',
    );

    Widget wrapOrb(AsbUpdateDownloadState st) {
      return MaterialApp(
        theme: AsbTheme.light(),
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: MediaQuery(
            data: const MediaQueryData(
              size: Size(360, 640),
              textScaler: TextScaler.linear(1.45),
            ),
            child: Scaffold(
              body: Center(
                child: AsbRaisedHorseCircle(
                  active: false,
                  surfaceColor: AsbColors.lightSurface,
                  arcColor: AsbColors.lightBorder,
                  horseColor: AsbColors.lightTextSecondary,
                  horseKey: const ValueKey('test-horse'),
                  hideHorse: false,
                  updateState: st,
                  onTap: () {},
                ),
              ),
            ),
          ),
        ),
      );
    }

    await tester.pumpWidget(wrapOrb(const AsbUpdateDownloadState()));
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.byKey(const ValueKey('test-horse')), findsOneWidget);

    await tester.pumpWidget(
      wrapOrb(
        const AsbUpdateDownloadState(
          phase: AsbUpdatePhase.downloading,
          progress: 0.45,
          receivedBytes: 13200000,
          totalBytes: 29400000,
          versionName: '1.0',
          info: sampleInfo,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('۴۵٪'), findsOneWidget);

    await tester.pumpWidget(
      wrapOrb(
        const AsbUpdateDownloadState(
          phase: AsbUpdatePhase.downloading,
          progress: 1.0,
          receivedBytes: 29400000,
          totalBytes: 29400000,
          versionName: '1.0',
          info: sampleInfo,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('۱۰۰٪'), findsOneWidget);

    await tester.pumpWidget(
      wrapOrb(
        const AsbUpdateDownloadState(
          phase: AsbUpdatePhase.verifying,
          progress: 1.0,
          versionName: '1.0',
          info: sampleInfo,
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 250));
    expect(tester.takeException(), isNull);
    expect(find.byIcon(Icons.verified_user_outlined), findsOneWidget);

    await tester.pumpWidget(
      wrapOrb(
        const AsbUpdateDownloadState(
          phase: AsbUpdatePhase.installing,
          progress: 1.0,
          versionName: '1.0',
          info: sampleInfo,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byIcon(Icons.check_rounded), findsOneWidget);

    await tester.pumpWidget(
      wrapOrb(
        const AsbUpdateDownloadState(
          phase: AsbUpdatePhase.error,
          versionName: '1.0',
          info: sampleInfo,
          errorMessage: 'خطا در دریافت',
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byIcon(Icons.refresh_rounded), findsOneWidget);
  });

  test(
      'Windows installer and runner prevent app_links_plugin.dll Access is denied during in-place update',
      () {
    final issFile = File('windows/installer/asbpub.iss');
    final issBytes = issFile.readAsBytesSync();
    expect(issBytes.length >= 3, isTrue);
    expect(issBytes[0], 0xEF);
    expect(issBytes[1], 0xBB);
    expect(issBytes[2], 0xBF);

    final iss = issFile.readAsStringSync();
    expect(iss, contains('overwritereadonly'));
    expect(iss, contains('StopRunningAsbPub'));
    expect(iss, contains('taskkill.exe'));
    expect(iss, contains('CanWriteInstallTarget'));
    expect(iss, contains("ShellExec('runas'"));
    expect(iss, contains('PrepareToInstall'));
    expect(iss, contains('InitializeUninstall'));
    expect(iss, contains('VersionInfoVersion={#AppVer}.{#AppCode}'));
    expect(iss, contains('VersionInfoProductVersion={#AppVer}'));
    expect(iss, contains('VersionInfoDescription='));

    final islFile = File('windows/installer/Persian.isl');
    final islBytes = islFile.readAsBytesSync();
    expect(islBytes.length >= 3, isTrue);
    expect(islBytes[0], 0xEF);
    expect(islBytes[1], 0xBB);
    expect(islBytes[2], 0xBF);

    final isl = islFile.readAsStringSync();
    expect(isl, contains('WizardReady=آماده‌ی شروع'));
    expect(isl, contains('ReadyLabel1=همه‌چیز برای نصب [name] روی رایانه‌ی شما آماده است.'));
    expect(isl, contains('ReadyLabel2b=برای ادامه، دکمه‌ی «نصب» را بزنید.'));

    final cpp = File('windows/runner/flutter_window.cpp').readAsStringSync();
    expect(
      cpp,
      contains('case WM_ENDSESSION:'),
    );
    final endSessionIdx = cpp.indexOf('case WM_ENDSESSION:');
    final closeIdx = cpp.indexOf('case WM_CLOSE:', endSessionIdx);
    final endSessionBlock = cpp.substring(endSessionIdx, closeIdx);
    expect(endSessionBlock, contains('::DestroyWindow(hwnd);'));
    expect(endSessionBlock, contains('::PostQuitMessage(0);'));
  });
}
