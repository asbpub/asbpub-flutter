import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/asb_colors.dart';
import '../../core/theme/asb_theme.dart';
import '../../core/utils/persian_utils.dart';
import '../../data/models/work.dart';
import '../../data/providers/catalog_provider.dart';
import '../../shared/widgets/asb_widgets.dart';
import '../work/work_detail_screen.dart';

/// Directory of all authors and translators (پدیدآورندگان).
class CreatorsScreen extends StatefulWidget {
  const CreatorsScreen({super.key});

  @override
  State<CreatorsScreen> createState() => _CreatorsScreenState();
}

class _CreatorsScreenState extends State<CreatorsScreen> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final p = context.asb;
    final catalog = context.watch<CatalogProvider>();
    final normQuery = PersianUtils.normalizePersian(_query);

    final filtered = normQuery.isEmpty
        ? catalog.creators
        : catalog.creators
            .where(
              (c) => PersianUtils.normalizePersian(c.name).contains(normQuery),
            )
            .toList(growable: false);

    return Scaffold(
      appBar: AppBar(
        title: Text(
          'پدیدآورندگان',
          style: TextStyle(
            fontFamily: AsbTheme.fontUi,
            fontSize: 17,
            fontWeight: FontWeight.w600,
            color: p.textPrimary,
          ),
        ),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
            child: TextField(
              onChanged: (v) => setState(() => _query = v),
              decoration: const InputDecoration(
                hintText: 'جست‌وجوی نویسنده یا مترجم…',
                prefixIcon: Icon(Icons.search_rounded, size: 20),
              ),
            ),
          ),
          Expanded(
            child: GridView.builder(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 32),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 3,
                crossAxisSpacing: 12,
                mainAxisSpacing: 14,
                childAspectRatio: 0.78,
              ),
              itemCount: filtered.length,
              itemBuilder: (context, index) {
                final creator = filtered[index];
                final count = catalog.worksForCreator(creator).length;
                return Material(
                  color: p.bgSurface,
                  borderRadius: BorderRadius.circular(12),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) =>
                              CreatorDetailScreen(creator: creator),
                        ),
                      );
                    },
                    child: Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: p.border),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          CreatorAvatar(creator: creator, radius: 30),
                          const SizedBox(height: 8),
                          Text(
                            creator.name,
                            textAlign: TextAlign.center,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: AsbTheme.fontUi,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: p.textPrimary,
                              height: 1.35,
                            ),
                          ),
                          if (count > 0) ...[
                            const SizedBox(height: 3),
                            Text(
                              '${PersianUtils.toPersianDigits(count)} اثر',
                              style: TextStyle(
                                fontFamily: AsbTheme.fontBody,
                                fontSize: 11,
                                color: p.textSecondary,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// Detail page for a single creator listing their authored/translated works.
class CreatorDetailScreen extends StatelessWidget {
  const CreatorDetailScreen({super.key, required this.creator});

  final CreatorItem creator;

  @override
  Widget build(BuildContext context) {
    final p = context.asb;
    final catalog = context.watch<CatalogProvider>();
    final works = catalog.worksForCreator(creator);

    return Scaffold(
      appBar: AppBar(
        title: Text(
          creator.name,
          style: TextStyle(
            fontFamily: AsbTheme.fontUi,
            fontSize: 16.5,
            fontWeight: FontWeight.w600,
            color: p.textPrimary,
          ),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 36),
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: p.bgSurface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: p.border),
            ),
            child: Column(
              children: [
                CreatorAvatar(creator: creator, radius: 46),
                const SizedBox(height: 12),
                Text(
                  creator.name,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: AsbTheme.fontDisplay,
                    fontSize: 22,
                    color: p.textPrimary,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${PersianUtils.toPersianDigits(works.length)} اثر در نشر اسب',
                  style: TextStyle(
                    fontFamily: AsbTheme.fontBody,
                    fontSize: 13,
                    color: p.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          const AsbOrnamentRule(),
          const SizedBox(height: 16),
          if (works.isEmpty)
            Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  'هنوز اثری برای این پدیدآورنده ثبت نشده‌است.',
                  style: TextStyle(
                    fontFamily: AsbTheme.fontBody,
                    color: p.textSecondary,
                  ),
                ),
              ),
            )
          else
            for (var i = 0; i < works.length; i++)
              AsbStoryRowCard(
                work: works[i],
                showDivider: i < works.length - 1,
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => WorkDetailScreen(work: works[i]),
                    ),
                  );
                },
              ),
        ],
      ),
    );
  }
}

class CreatorAvatar extends StatelessWidget {
  const CreatorAvatar({
    super.key,
    required this.creator,
    this.radius = 28,
  });

  final CreatorItem creator;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final p = context.asb;
    final fallback = CircleAvatar(
      radius: radius,
      backgroundColor: AsbColors.accentOchre.withAlpha(35),
      child: Text(
        creator.name.isNotEmpty ? creator.name.characters.first : 'ا',
        style: TextStyle(
          fontFamily: AsbTheme.fontDisplay,
          fontSize: radius * 0.75,
          color: AsbColors.accentOchre,
        ),
      ),
    );

    if (creator.imageUrl.isEmpty) return fallback;

    return Container(
      width: radius * 2,
      height: radius * 2,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: p.border, width: 1.2),
      ),
      clipBehavior: Clip.antiAlias,
      child: CachedNetworkImage(
        imageUrl: creator.imageUrl,
        fit: BoxFit.cover,
        placeholder: (_, __) => fallback,
        errorWidget: (_, __, ___) => fallback,
      ),
    );
  }
}
