import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Probe test ensuring every clickable `InkWell` in key desktop surfaces
/// explicitly sets `mouseCursor:` so hovering shows the hand cursor on
/// Windows and macOS.
void main() {
  int findCallEnd(String s, int openParenIdx) {
    var depth = 0;
    String? inStr;
    for (var i = openParenIdx; i < s.length; i++) {
      final ch = s[i];
      if (inStr != null) {
        if (ch == '\\') {
          i++;
          continue;
        }
        if (ch == inStr) inStr = null;
        continue;
      }
      if (ch == "'" || ch == '"') {
        inStr = ch;
        continue;
      }
      if (ch == '/' && i + 1 < s.length && s[i + 1] == '/') {
        final nl = s.indexOf('\n', i);
        i = nl == -1 ? s.length : nl;
        continue;
      }
      if (ch == '/' && i + 1 < s.length && s[i + 1] == '*') {
        final end = s.indexOf('*/', i + 2);
        i = end == -1 ? s.length : end + 1;
        continue;
      }
      if (ch == '(') {
        depth++;
      } else if (ch == ')') {
        depth--;
        if (depth == 0) return i;
      }
    }
    return -1;
  }

  bool hasTopLevelArg(String body, String argName) {
    var depth = 0;
    String? inStr;
    final pat = RegExp(r'\b' + RegExp.escape(argName) + r'\s*:');
    for (var i = 0; i < body.length; i++) {
      final ch = body[i];
      if (inStr != null) {
        if (ch == '\\') {
          i++;
          continue;
        }
        if (ch == inStr) inStr = null;
        continue;
      }
      if (ch == "'" || ch == '"') {
        inStr = ch;
        continue;
      }
      if (ch == '/' && i + 1 < body.length && body[i + 1] == '/') {
        final nl = body.indexOf('\n', i);
        i = nl == -1 ? body.length : nl;
        continue;
      }
      if (ch == '(' || ch == '[' || ch == '{') {
        depth++;
      } else if (ch == ')' || ch == ']' || ch == '}') {
        depth--;
      } else if (depth == 0) {
        final prevOk = i == 0 ||
            !RegExp(r'[A-Za-z0-9_]').hasMatch(body[i - 1]);
        if (prevOk) {
          final m = pat.matchAsPrefix(body, i);
          if (m != null) return true;
        }
      }
    }
    return false;
  }

  test('All clickable InkWells in desktop surfaces declare mouseCursor', () {
    final targets = <String>[
      'lib/features/home/home_screen.dart',
      'lib/features/shell/desktop_top_bar.dart',
      'lib/shared/widgets/work_card.dart',
      'lib/features/catalog',
      'lib/features/work',
    ];
    final missing = <String>[];
    final inkWellRe = RegExp(r'\bInkWell\(');

    for (final target in targets) {
      final entity = FileSystemEntity.isDirectorySync(target)
          ? Directory(target).listSync(recursive: true)
          : <FileSystemEntity>[File(target)];
      for (final f in entity) {
        if (f is! File || !f.path.endsWith('.dart')) continue;
        final src = f.readAsStringSync();
        for (final m in inkWellRe.allMatches(src)) {
          final openIdx = m.end - 1;
          final closeIdx = findCallEnd(src, openIdx);
          if (closeIdx == -1) continue;
          final body = src.substring(openIdx + 1, closeIdx);
          if (!hasTopLevelArg(body, 'onTap')) continue;
          if (!hasTopLevelArg(body, 'mouseCursor')) {
            final line =
                '\n'.allMatches(src.substring(0, m.start)).length + 1;
            missing.add('${f.path}:$line');
          }
        }
      }
    }

    expect(
      missing,
      isEmpty,
      reason: 'Clickable InkWells missing mouseCursor:\n${missing.join('\n')}',
    );
  });
}
