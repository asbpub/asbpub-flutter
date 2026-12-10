import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/models/series_model.dart';
import '../../core/models/work_summary.dart';
import '../../core/providers/catalog_providers.dart';
import '../../core/theme/asb_tokens.dart';
import '../../core/utils/persian_utils.dart';
import '../../shared/widgets/asb_editorial_widgets.dart';
import '../../shared/widgets/asb_pull_to_refresh.dart';
import '../../shared/widgets/work_card.dart';

class SeriesScreen extends ConsumerWidget {
  const SeriesScreen({super.key, required this.seriesSlug});

  final String seriesSlug;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final catalog = ref.watch(catalogProvider);
    final palette = context.asb;

    SeriesModel? series;
    for (final s in catalog.series) {
      if (s.slug == seriesSlug) {
        series = s;
        break;
      }
    }

    return Scaffold(
      appBar: const AsbWordmarkHeader(showBack: true),
      body: AsbPullToRefresh(
        onRefresh: () => ref.read(catalogProvider.notifier).refresh(),
        child: series == null
            ? ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                children: [
                  const SizedBox(height: 140),
                  Center(
                    child: Text(
                      'مجموعه‌ی مورد نظر پیدا نشد.',
                      style: TextStyle(color: palette.textMuted),
                    ),
                  ),
                ],
              )
            : CustomScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                slivers: [
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
                    child: Column(
                      children: [
                        Text(
                          series.name,
                          textAlign: TextAlign.center,
                          style: Theme.of(context)
                              .textTheme
                              .headlineSmall
                              ?.copyWith(
                                fontFamily: AsbFonts.reading,
                                fontWeight: FontWeight.w600,
                              ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          [
                            if (series.author.isNotEmpty) series.author,
                            if (series.translator.isNotEmpty)
                              'ترجمه‌ی ${series.translator}',
                            '${PersianUtils.toPersianDigits(series.works.length)} اثر',
                          ].join(' · '),
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontFamily: AsbFonts.ui,
                            fontSize: 13,
                            color: palette.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                SliverLayoutBuilder(
                  builder: (context, constraints) {
                    final metrics = computeAsbBookGridMetrics(
                      maxWidth: constraints.crossAxisExtent,
                      textScale: MediaQuery.textScalerOf(context).scale(1.0),
                      hasExtraBadge: true,
                      horizontalPadding: 32.0,
                    );
                    return SliverPadding(
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 48),
                      sliver: SliverGrid(
                        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: metrics.crossAxisCount,
                          mainAxisSpacing: metrics.mainAxisSpacing,
                          crossAxisSpacing: metrics.crossAxisSpacing,
                          mainAxisExtent: metrics.mainAxisExtent,
                        ),
                        delegate: SliverChildBuilderDelegate(
                          (context, index) {
                            final item = series!.works[index];
                            final summary = WorkSummary(
                              bookId: item.bookId,
                              slug: item.slug,
                              title: item.title,
                              author: item.author,
                              translator: item.translator,
                              url: item.url,
                              key: item.key,
                              cover: item.cover,
                              category: item.category,
                              isPremium: item.isPremium,
                              price: item.price,
                              isReaderEnabled: true,
                            );
                            return WorkCard(
                              work: summary,
                              width: null,
                              compact: metrics.compact,
                              pinPillToBottom: true,
                              orderBadge: item.order ?? (index + 1),
                              onTap: () => context.push(
                                '/work/${summary.slug}',
                                extra: summary,
                              ),
                            );
                          },
                          childCount: series!.works.length,
                        ),
                      ),
                    );
                  },
                ),
              ],
            ),
      ),
    );
  }
}
