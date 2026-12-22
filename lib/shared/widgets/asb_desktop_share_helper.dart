import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/theme/asb_tokens.dart';
import 'asb_icons.dart';
import 'asb_toast.dart';

/// Saves [bytes] directly into the user's Downloads folder on Windows/macOS
/// (falling back to the application documents directory if unavailable).
Future<File> saveBytesToDownloads(Uint8List bytes, String filename) async {
  Directory? targetDir;
  if (!kIsWeb && (Platform.isWindows || Platform.isMacOS || Platform.isLinux)) {
    try {
      final home = Platform.isWindows
          ? Platform.environment['USERPROFILE']
          : Platform.environment['HOME'];
      if (home != null && home.isNotEmpty) {
        final dl = Directory(p.join(home, 'Downloads'));
        if (await dl.exists()) {
          targetDir = dl;
        }
      }
    } catch (_) {}
  }
  targetDir ??= await getApplicationDocumentsDirectory();
  final safeName = filename.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
  final file = File(p.join(targetDir.path, safeName));
  await file.writeAsBytes(bytes, flush: true);
  return file;
}

/// Reveals [filePath] highlighted inside Windows Explorer or macOS Finder.
Future<void> revealFileInExplorer(String filePath) async {
  try {
    if (!kIsWeb && Platform.isWindows) {
      await Process.start(
        'explorer.exe',
        ['/select,', filePath],
        mode: ProcessStartMode.detached,
      );
      return;
    }
    if (!kIsWeb && Platform.isMacOS) {
      await Process.start(
        'open',
        ['-R', filePath],
        mode: ProcessStartMode.detached,
      );
    }
  } catch (_) {}
}

/// Strips [url] from [text] so share intents that accept both `url=` and
/// `text=` (Telegram, X) do not display the link twice.
String stripDuplicateUrlFromShareText(String text, String url) {
  final cleanUrl = url.trim();
  if (cleanUrl.isEmpty) return text.trim();
  return text
      .replaceAll(cleanUrl, '')
      .replaceAll(RegExp(r'\n{3,}'), '\n\n')
      .trim();
}

/// Clean desktop share dialog replacing the empty Windows UWP Share popup
/// with one-click copy, Telegram, X, and WhatsApp links.
Future<void> showAsbDesktopLinkShareDialog(
  BuildContext context, {
  required String title,
  required String url,
  required String text,
}) {
  final cleanUrl = url.trim();
  final cleanText = text.trim();
  final dedupedText = stripDuplicateUrlFromShareText(cleanText, cleanUrl);
  final encodedUrl = Uri.encodeComponent(cleanUrl);
  final encodedText = Uri.encodeComponent(dedupedText);
  final waText = Uri.encodeComponent(
    cleanUrl.isNotEmpty ? '$dedupedText\n$cleanUrl' : dedupedText,
  );

  return showDialog<void>(
    context: context,
    builder: (dlgCtx) {
      final palette = dlgCtx.asb;
      final isDark = Theme.of(dlgCtx).brightness == Brightness.dark;
      return Directionality(
        textDirection: TextDirection.rtl,
        child: Dialog(
          backgroundColor: isDark ? AsbColors.charcoalMain : AsbColors.lightSurface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(color: palette.border),
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400),
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          title,
                          style: TextStyle(
                            fontFamily: AsbFonts.display,
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                            color: palette.textPrimary,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'بستن',
                        onPressed: () => Navigator.of(dlgCtx).pop(),
                        icon: AsbSvgIcon(
                          AsbIcons.close,
                          size: 18,
                          color: palette.textSecondary,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: () async {
                      await Clipboard.setData(
                        ClipboardData(
                          text: cleanUrl.isNotEmpty ? cleanUrl : cleanText,
                        ),
                      );
                      if (dlgCtx.mounted) Navigator.of(dlgCtx).pop();
                      if (context.mounted) {
                        showAsbToast(context, 'نشانی کپی شد.');
                      }
                    },
                    style: FilledButton.styleFrom(
                      backgroundColor: AsbColors.ochre,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    icon: const AsbSvgIcon(
                      AsbIcons.copy,
                      size: 16,
                      color: Colors.white,
                    ),
                    label: const Text(
                      'کپی نشانی',
                      style: TextStyle(
                        fontFamily: AsbFonts.ui,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    alignment: WrapAlignment.center,
                    children: [
                      _DesktopShareActionChip(
                        label: 'تلگرام',
                        svgIcon: AsbIcons.telegram,
                        onTap: () => launchUrl(
                          Uri.parse(
                            'https://t.me/share/url?url=$encodedUrl&text=$encodedText',
                          ),
                          mode: LaunchMode.externalApplication,
                        ),
                      ),
                      _DesktopShareActionChip(
                        label: 'ایکس',
                        svgIcon: AsbIcons.xTwitter,
                        onTap: () => launchUrl(
                          Uri.parse(
                            'https://x.com/intent/tweet?text=$encodedText&url=$encodedUrl',
                          ),
                          mode: LaunchMode.externalApplication,
                        ),
                      ),
                      _DesktopShareActionChip(
                        label: 'واتساپ',
                        svgIcon: AsbIcons.whatsapp,
                        onTap: () => launchUrl(
                          Uri.parse('https://wa.me/?text=$waText'),
                          mode: LaunchMode.externalApplication,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );
}

class _DesktopShareActionChip extends StatelessWidget {
  const _DesktopShareActionChip({
    required this.label,
    required this.svgIcon,
    required this.onTap,
  });

  final String label;
  final String svgIcon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        mouseCursor: SystemMouseCursors.click,
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: palette.border),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              AsbSvgIcon(svgIcon, size: 15, color: palette.textPrimary),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  fontFamily: AsbFonts.ui,
                  fontSize: 12.8,
                  fontWeight: FontWeight.w600,
                  color: palette.textPrimary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
