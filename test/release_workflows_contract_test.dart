import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('release workflows sync directly to Chabokan FTP and trigger Vercel hook', () {
    final android = File('.github/workflows/release-android.yml').readAsStringSync();
    final desktop = File('.github/workflows/release-desktop.yml').readAsStringSync();

    for (final entry in [('release-android.yml', android), ('release-desktop.yml', desktop)]) {
      final (name, src) = entry;
      expect(src, contains('sync_chabokan_ftp.py'), reason: '$name missing FTP sync');
      expect(src, contains('VERCEL_DEPLOY_HOOK'), reason: '$name missing Vercel hook');
      expect(src, contains(r"tr -d '\r\n'"), reason: '$name must trim hook secret');
      expect(
        src,
        contains('continue-on-error: true'),
        reason: '$name must not fail if private asbpub dispatch is paused',
      );
    }

    expect(android, contains('--upload-platforms android'));
    expect(desktop, contains('--upload-platforms windows,macos'));
    expect(desktop, contains('uses: actions/checkout@v5'));
  });

  test('sync-mirrors.yml references sync_chabokan_ftp.py and VERCEL_DEPLOY_HOOK', () {
    final sync = File('.github/workflows/sync-mirrors.yml').readAsStringSync();
    expect(sync, contains('workflow_dispatch'));
    expect(sync, contains('sync_chabokan_ftp.py'));
    expect(sync, contains('VERCEL_DEPLOY_HOOK'));
    expect(sync, contains(r"tr -d '\r\n'"));
  });

  test('sync_chabokan_ftp.py defaults to /app/download and never references nginx.conf', () {
    final script = File('.github/scripts/sync_chabokan_ftp.py').readAsStringSync();
    expect(script, contains('DEFAULT_REMOTE_DIR = "/app/download"'));
    expect(script, isNot(contains('nginx.conf')));
    expect(script, contains('SHA256 mismatch'));
  });
}
