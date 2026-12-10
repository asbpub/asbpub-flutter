import 'dart:async';

import 'package:asbpub_app/core/services/app_link_handler.dart';
import 'package:asbpub_app/core/services/update_service.dart';
import 'package:asbpub_app/core/theme/asb_theme.dart';
import 'package:asbpub_app/shared/widgets/asb_pull_to_refresh.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('AsbAppLinkHandler resolves canonical work URLs, #reader, and payment returns',
      () {
    final story = AsbAppLinkHandler.resolveUri(
      Uri.parse('https://www.asbpub.ir/short-story/philip-k-dick/small-town/'),
    );
    expect(story?.routePath, '/short-story/philip-k-dick/small-town');
    expect(story?.refreshOwnership, isFalse);

    final reader = AsbAppLinkHandler.resolveUri(
      Uri.parse('https://www.asbpub.ir/short-story/fredric-brown/dont-look-behind-you#reader'),
    );
    expect(reader?.routePath, '/reader/dont-look-behind-you');

    final paid = AsbAppLinkHandler.resolveUri(
      Uri.parse('https://www.asbpub.ir/short-story/fredric-brown/dont-look-behind-you?payment=success'),
    );
    expect(paid?.routePath, '/short-story/fredric-brown/dont-look-behind-you');
    expect(paid?.refreshOwnership, isTrue);
    expect(paid?.toastIsError, isFalse);
    expect(paid?.toastMessage, contains('تأیید شد'));

    final failed = AsbAppLinkHandler.resolveUri(
      Uri.parse('https://www.asbpub.ir/library?payment=failed'),
    );
    expect(failed?.routePath, '/library');
    expect(failed?.toastIsError, isTrue);
  });

  test('AppUpdateInfo compares against v0.7 build 12', () {
    final olderOrSame = AppUpdateInfo.fromJson({
      'versionCode': kCurrentAppVersionCode,
      'versionName': '0.7',
      'url': '/download/asbpub-0.7.apk',
    });
    expect(olderOrSame.isNewer, isFalse);
    expect(kCurrentAppVersionLabel, '۰.۷');

    final newer = AppUpdateInfo.fromJson({
      'versionCode': kCurrentAppVersionCode + 1,
      'versionName': '0.8',
      'url': '/download/asbpub-0.8.apk',
    });
    expect(newer.isNewer, isTrue);
    expect(newer.downloadUrl, 'https://www.asbpub.ir/download/asbpub-0.8.apk');
  });

  testWidgets('AsbPullToRefresh triggers on pull down and displays AsbLoadingDots',
      (tester) async {
    var refreshCalls = 0;
    final completer = Completer<void>();

    await tester.pumpWidget(
      MaterialApp(
        theme: AsbTheme.light(),
        home: Scaffold(
          body: AsbPullToRefresh(
            onRefresh: () {
              refreshCalls += 1;
              return completer.future;
            },
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              children: const [
                SizedBox(height: 200, child: Center(child: Text('محتوا'))),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Drag down far enough to pass arm threshold (72 / 0.55 ~= 131px -> drag 220px).
    await tester.drag(find.text('محتوا'), const Offset(0, 220));
    await tester.pump();

    expect(refreshCalls, 1);
    expect(find.byType(AsbLoadingDots), findsOneWidget);

    completer.complete();
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    expect(find.byType(AsbLoadingDots), findsNothing);
  });
}
