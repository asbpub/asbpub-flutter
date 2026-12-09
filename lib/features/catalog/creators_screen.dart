import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/models/creator_model.dart';
import '../../core/models/work_summary.dart';
import '../../core/providers/catalog_providers.dart';
import '../../core/theme/asb_tokens.dart';
import '../../core/utils/persian_utils.dart';
import '../../shared/widgets/asb_editorial_widgets.dart';
import '../../shared/widgets/work_card.dart';

class CreatorsDirectoryScreen extends ConsumerWidget {
  const CreatorsDirectoryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final catalog = ref.watch(catalogProvider);
    final palette = context.asb;

    return Scaffold(
      appBar: const AsbWordmarkHeader(showBack: true),
      body: catalog.creators.isEmpty
          ? Center(
              child: Text(
                'فهرست پدیدآورندگان هنوز بارگذاری نشده است.',
                style: TextStyle(color: palette.textMuted),
              ),
            )
          : CustomScrollView(
              slivers: [
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 48),
                  sliver: SliverList.separated(
                    itemCount: catalog.creators.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (context, index) {
                      final c = catalog.creators[index];
                      return ListTile(
                        tileColor: palette.surface,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                          side: BorderSide(color: palette.border),
                        ),
                        leading: CircleAvatar(
                          radius: 24,
                          backgroundColor: palette.surfaceAlt,
                          backgroundImage: c.fullImageUrl.isNotEmpty
                              ? CachedNetworkImageProvider(c.fullImageUrl)
                              : null,
                          child: c.fullImageUrl.isEmpty
                              ? Icon(
                                  Icons.person_rounded,
                                  color: palette.textMuted,
                                )
                              : null,
                        ),
                        title: Text(
                          c.name,
                          style: const TextStyle(
                            fontFamily: AsbFonts.reading,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        subtitle: Text(
                          [
                            if (c.roles.isNotEmpty) c.roles.join('، '),
                            '${PersianUtils.toPersianDigits(c.totalWorksCount)} اثر',
                          ].join(' · '),
                          style: TextStyle(
                            fontSize: 12,
                            color: palette.textMuted,
                          ),
                        ),
                        trailing: const Icon(Icons.chevron_left_rounded),
                        onTap: () => context.push('/creators/${c.slug}'),
                      );
                    },
                  ),
                ),
              ],
            ),
    );
  }
}

class CreatorProfileScreen extends ConsumerWidget {
  const CreatorProfileScreen({super.key, required this.creatorSlug});

  final String creatorSlug;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final catalog = ref.watch(catalogProvider);
    final palette = context.asb;

    CreatorModel? creator;
    for (final c in catalog.creators) {
      if (c.slug == creatorSlug) {
        creator = c;
        break;
      }
    }

    return Scaffold(
      appBar: const AsbWordmarkHeader(showBack: true),
      body: creator == null
          ? Center(
              child: Text(
                'پروفایل پدیدآورنده پیدا نشد.',
                style: TextStyle(color: palette.textMuted),
              ),
            )
          : ListView(
              padding: EdgeInsets.zero,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 48),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Center(
                        child: CircleAvatar(
                          radius: 48,
                          backgroundColor: palette.surfaceAlt,
                          backgroundImage: creator.fullImageUrl.isNotEmpty
                              ? CachedNetworkImageProvider(
                                  creator.fullImageUrl,
                                )
                              : null,
                          child: creator.fullImageUrl.isEmpty
                              ? Icon(
                                  Icons.person_rounded,
                                  size: 40,
                                  color: palette.textMuted,
                                )
                              : null,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        creator.name,
                        textAlign: TextAlign.center,
                        style: Theme.of(context)
                            .textTheme
                            .headlineSmall
                            ?.copyWith(
                              fontFamily: AsbFonts.display,
                              fontWeight: FontWeight.w700,
                            ),
                      ),
                      if (creator.roles.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Text(
                          creator.roles.join(' · '),
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontFamily: AsbFonts.ui,
                            fontSize: 13,
                            color: AsbColors.ochre,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                      if (creator.bioHtml.isNotEmpty) ...[
                        const SizedBox(height: 16),
                        Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: palette.surface,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: palette.border),
                          ),
                          child: Text(
                            _stripHtml(creator.bioHtml),
                            style: Theme.of(context)
                                .textTheme
                                .bodyMedium
                                ?.copyWith(
                                  fontFamily: AsbFonts.primary,
                                  height: 1.85,
                                ),
                          ),
                        ),
                      ],
                      const SizedBox(height: 20),
                      _CreatorWorksSection(
                        title: 'آثار تألیفی',
                        refs: creator.authoredWorks,
                      ),
                      _CreatorWorksSection(
                        title: 'ترجمه‌ها',
                        refs: creator.translatedWorks,
                      ),
                      _CreatorWorksSection(
                        title: 'ویراستاری‌ها',
                        refs: creator.editedWorks,
                      ),
                      _CreatorWorksSection(
                        title: 'طراحی جلدها',
                        refs: creator.designedWorks,
                      ),
                    ],
                  ),
                ),
              ],
            ),
    );
  }

  String _stripHtml(String html) {
    return html
        .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
        .replaceAll(RegExp(r'</p>', caseSensitive: false), '\n\n')
        .replaceAll(RegExp(r'<[^>]+>'), '')
        .trim();
  }
}

class _CreatorWorksSection extends StatelessWidget {
  const _CreatorWorksSection({required this.title, required this.refs});

  final String title;
  final List<CreatorWorkRef> refs;

  @override
  Widget build(BuildContext context) {
    if (refs.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontFamily: AsbFonts.reading,
                fontWeight: FontWeight.w600,
              ),
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 316,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: refs.length,
            separatorBuilder: (_, _) => const SizedBox(width: 12),
            itemBuilder: (context, index) {
              final r = refs[index];
              final summary = WorkSummary(
                bookId: r.slug,
                slug: r.slug,
                title: r.title,
                author: '',
                translator: '',
                url: r.url,
                key: r.url,
                cover: r.cover,
                category: r.category,
                isPremium: r.isPremium,
                price: r.price,
                isReaderEnabled: true,
              );
              return WorkCard(
                work: summary,
                showCategoryBadge: true,
                onTap: () =>
                    context.push('/work/${summary.slug}', extra: summary),
              );
            },
          ),
        ),
        const SizedBox(height: 18),
      ],
    );
  }
}
