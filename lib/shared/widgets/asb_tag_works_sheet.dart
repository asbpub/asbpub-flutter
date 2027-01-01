import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/models/work_summary.dart';
import '../../core/providers/catalog_providers.dart';
import '../../core/theme/asb_tokens.dart';
import '../../core/utils/platform_utils.dart';
import 'asb_adaptive_sheet.dart';
import 'asb_icons.dart';

void showAsbTagWorksSheet(
  BuildContext context,
  WidgetRef ref, {
  required String tag,
  required List<WorkSummary> allBooks,
  String? headingPrefix,
}) {
  final rootRouter = GoRouter.of(context);
  final needle = tag.trim();
  final slugTags =
      ref.read(searchIndexBySlugTagsProvider).valueOrNull ?? const {};
  final matches = allBooks.where((b) {
    final snippet = ref.read(workSnippetProvider(b.slug)).valueOrNull;
    if (snippet != null && snippet.tags.any((t) => t.trim() == needle)) {
      return true;
    }
    final indexed = slugTags[b.slug];
    if (indexed != null && indexed.any((t) => t.trim() == needle)) {
      return true;
    }
    return false;
  }).toList(growable: false);

  showAsbAdaptiveSheet<void>(
    context: context,
    useRootNavigator: true,
    desktopMaxWidth: 460.0,
    builder: (sheetCtx) {
      final palette = sheetCtx.asb;
      final bottomPad = isDesktopNative ? 0.0 : MediaQuery.paddingOf(sheetCtx).bottom;
      return Directionality(
        textDirection: TextDirection.rtl,
        child: Container(
          padding: EdgeInsets.fromLTRB(18, 16, 18, 18 + bottomPad),
          decoration: BoxDecoration(
            color: palette.surface,
            borderRadius: isDesktopNative
                ? BorderRadius.circular(20)
                : const BorderRadius.vertical(top: Radius.circular(20)),
            border: isDesktopNative ? Border.all(color: palette.border) : null,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '${headingPrefix ?? 'آثار با برچسب'} #$tag',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: AsbFonts.display,
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        color: palette.textPrimary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  InkWell(
                    mouseCursor: SystemMouseCursors.click,
                    onTap: () => Navigator.of(sheetCtx).pop(),
                    borderRadius: BorderRadius.circular(9),
                    child: Padding(
                      padding: const EdgeInsets.all(6),
                      child: AsbSvgIcon(
                        AsbIcons.close,
                        size: 20,
                        color: palette.textSecondary,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (matches.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 18),
                  child: Text(
                    'اثر دیگری با این برچسب یافت نشد.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontFamily: AsbFonts.primary,
                      fontSize: 14,
                      color: palette.textSecondary,
                    ),
                  ),
                )
              else
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 340),
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: matches.length,
                    separatorBuilder: (_, _) =>
                        Divider(height: 1, color: palette.border),
                    itemBuilder: (_, idx) {
                      final w = matches[idx];
                      return ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                          w.title,
                          style: TextStyle(
                            fontFamily: AsbFonts.primary,
                            fontSize: 14.5,
                            fontWeight: FontWeight.w600,
                            color: palette.textPrimary,
                          ),
                        ),
                        subtitle: w.author.isNotEmpty
                            ? Text(
                                w.author,
                                style: TextStyle(
                                  fontFamily: AsbFonts.ui,
                                  fontSize: 12.5,
                                  color: palette.textSecondary,
                                ),
                              )
                            : null,
                        trailing: AsbSvgIcon(
                          AsbIcons.chevronLeft,
                          size: 16,
                          color: palette.textMuted,
                        ),
                        onTap: () {
                          Navigator.of(sheetCtx).pop();
                          rootRouter.push('/work/${w.slug}', extra: w);
                        },
                      );
                    },
                  ),
                ),
            ],
          ),
        ),
      );
    },
  );
}
