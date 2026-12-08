import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/work_summary.dart';
import '../../core/providers/catalog_providers.dart';
import '../../core/theme/asb_tokens.dart';
import '../../core/utils/persian_utils.dart';

class WorkPreviewScreen extends ConsumerWidget {
  const WorkPreviewScreen({
    super.key,
    required this.slug,
    this.initialWork,
  });

  final String slug;
  final WorkSummary? initialWork;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final catalog = ref.watch(catalogProvider);
    final palette = context.asb;

    WorkSummary? work = initialWork;
    if (work == null) {
      for (final b in catalog.books) {
        if (b.slug == slug) {
          work = b;
          break;
        }
      }
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(
          work?.title ?? 'اثر',
          style: const TextStyle(fontFamily: AsbFonts.reading),
        ),
      ),
      body: work == null
          ? Center(
              child: Text(
                'اثر مورد نظر پیدا نشد.',
                style: TextStyle(color: palette.textMuted),
              ),
            )
          : ListView(
              padding: const EdgeInsets.all(20),
              children: [
                Center(
                  child: SizedBox(
                    width: 180,
                    child: AspectRatio(
                      aspectRatio: 2 / 3,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(14),
                        child: work.fullCoverUrl.isNotEmpty
                            ? CachedNetworkImage(
                                imageUrl: work.fullCoverUrl,
                                fit: BoxFit.cover,
                              )
                            : ColoredBox(color: palette.surfaceAlt),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                Text(
                  work.title,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                        fontFamily: AsbFonts.reading,
                        fontWeight: FontWeight.w600,
                      ),
                ),
                const SizedBox(height: 8),
                if (work.author.isNotEmpty)
                  Text(
                    work.author,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontFamily: AsbFonts.ui,
                      fontSize: 15,
                      color: AsbColors.ochre,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                if (work.translator.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    'ترجمه‌ی ${work.translator}',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: palette.textMuted),
                  ),
                ],
                const SizedBox(height: 16),
                Center(
                  child: Chip(
                    label: Text(
                      '${PersianUtils.categoryLabel(work.category)} · ${work.isPremium ? PersianUtils.formatToman(work.price) : 'رایگان'}',
                    ),
                  ),
                ),
              ],
            ),
    );
  }
}
