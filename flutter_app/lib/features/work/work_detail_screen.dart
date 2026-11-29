import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/theme/asb_colors.dart';
import '../../core/theme/asb_theme.dart';
import '../../core/utils/persian_utils.dart';
import '../../data/models/work.dart';
import '../../data/providers/catalog_provider.dart';
import '../../shared/widgets/asb_widgets.dart';
import '../catalog/category_screen.dart';
import '../creators/creators_screen.dart';

/// Work landing/detail screen (Phase 1), wired to live /api/view & /api/like.
/// In Phase 3, the primary action launches the native E-Reader directly.
class WorkDetailScreen extends StatefulWidget {
  const WorkDetailScreen({super.key, required this.work});

  final WorkItem work;

  @override
  State<WorkDetailScreen> createState() => _WorkDetailScreenState();
}

class _WorkDetailScreenState extends State<WorkDetailScreen> {
  WorkStats? _stats;
  bool _loadingStats = true;
  bool _togglingLike = false;

  @override
  void initState() {
    super.initState();
    _loadStats();
  }

  Future<void> _loadStats() async {
    final api = context.read<CatalogProvider>().api;
    try {
      final result = await api.fetchOrRegisterWorkStats(widget.work);
      if (mounted) {
        setState(() {
          _stats = result;
          _loadingStats = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _loadingStats = false);
      }
    }
  }

  Future<void> _onToggleLike() async {
    if (_togglingLike) return;
    final current =
        _stats ?? const WorkStats(views: 0, likes: 0, hasLiked: false);
    setState(() => _togglingLike = true);
    final api = context.read<CatalogProvider>().api;
    final updated = await api.toggleLike(widget.work, current);
    if (mounted) {
      setState(() {
        _stats = updated;
        _togglingLike = false;
      });
    }
  }

  Future<void> _openOnWeb() async {
    final uri = Uri.tryParse(widget.work.webUrl);
    if (uri != null) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.asb;
    final catalog = context.watch<CatalogProvider>();
    final work = widget.work;
    final creator = catalog.findCreatorByName(work.author);

    final related = catalog
        .worksForCategory(work.categoryGroup)
        .where((w) => w.slug != work.slug)
        .take(6)
        .toList(growable: false);

    return Scaffold(
      appBar: AppBar(
        title: Text(
          work.categoryTitle,
          style: TextStyle(
            fontFamily: AsbTheme.fontUi,
            fontSize: 16,
            fontWeight: FontWeight.w600,
            color: p.textPrimary,
          ),
        ),
        actions: [
          IconButton(
            tooltip: 'باز کردن در وبگاه نشر اسب',
            onPressed: _openOnWeb,
            icon: const Icon(Icons.open_in_new_rounded, size: 20),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 40),
        children: [
          // Editorial Hero Card
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: p.bgSurface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: p.border),
            ),
            child: Column(
              children: [
                SizedBox(
                  width: 170,
                  height: 254,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(10),
                      boxShadow: const [
                        BoxShadow(
                          color: Color(0x33000000),
                          blurRadius: 20,
                          offset: Offset(0, 10),
                        ),
                      ],
                    ),
                    child: AsbBookCover(
                      coverUrl: work.coverUrl,
                      title: work.title,
                      width: 170,
                      height: 254,
                      borderRadius: 10,
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                Text(
                  work.categoryTitle,
                  style: TextStyle(
                    fontFamily: AsbTheme.fontUi,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: p.foldAccent,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  work.title,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: AsbTheme.fontDisplay,
                    fontSize: 25,
                    color: p.textPrimary,
                    height: 1.35,
                  ),
                ),
                const SizedBox(height: 8),
                if (work.author.isNotEmpty)
                  InkWell(
                    onTap: creator == null
                        ? null
                        : () {
                            Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) =>
                                    CreatorDetailScreen(creator: creator),
                              ),
                            );
                          },
                    borderRadius: BorderRadius.circular(6),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      child: Text(
                        work.author,
                        style: TextStyle(
                          fontFamily: AsbTheme.fontBody,
                          fontSize: 14.5,
                          fontWeight: FontWeight.w600,
                          color: creator != null
                              ? AsbColors.accentOchre
                              : p.textPrimary,
                        ),
                      ),
                    ),
                  ),
                if (work.translator.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    'ترجمه‌ی ${work.translator}',
                    style: TextStyle(
                      fontFamily: AsbTheme.fontBody,
                      fontSize: 13.5,
                      color: p.textSecondary,
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                AsbAccessBadge(work: work),
                const SizedBox(height: 18),
                // Live View & Like Stats Row
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    _StatPill(
                      icon: Icons.visibility_outlined,
                      label: _loadingStats
                          ? '…'
                          : PersianUtils.toPersianDigits(_stats?.views ?? 0),
                      caption: 'بازدید',
                    ),
                    const SizedBox(width: 12),
                    InkWell(
                      onTap: _onToggleLike,
                      borderRadius: BorderRadius.circular(10),
                      child: _StatPill(
                        icon: (_stats?.hasLiked ?? false)
                            ? Icons.favorite_rounded
                            : Icons.favorite_border_rounded,
                        iconColor: (_stats?.hasLiked ?? false)
                            ? AsbColors.mountainRed
                            : null,
                        label: _loadingStats
                            ? '…'
                            : PersianUtils.toPersianDigits(_stats?.likes ?? 0),
                        caption: 'پسند',
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                // Primary CTA
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: _openOnWeb,
                    icon: Icon(
                      work.isPremium
                          ? Icons.lock_open_rounded
                          : Icons.menu_book_rounded,
                      size: 18,
                    ),
                    label: Text(
                      work.isPremium
                          ? 'مشاهده و خرید اثر در وبگاه نشر اسب'
                          : 'خواندن متن کامل در وبگاه نشر اسب',
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: p.bgBody,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: p.border),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.auto_stories_outlined,
                        size: 18,
                        color: AsbColors.accentOchre,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'کتاب‌خوان بومی فلاتر (با فونت‌های وزیرمتن، لوتوس و نازنین، هایلایت و پاورقی تعاملی) در مرحله‌ی ۳ به همین دکمه متصل می‌شود.',
                          style: TextStyle(
                            fontFamily: AsbTheme.fontBody,
                            fontSize: 12,
                            color: p.textSecondary,
                            height: 1.6,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // Tags
          if (work.tags.isNotEmpty) ...[
            const SizedBox(height: 24),
            Text(
              'برچسب‌ها و موضوع‌ها',
              style: TextStyle(
                fontFamily: AsbTheme.fontUi,
                fontSize: 15.5,
                fontWeight: FontWeight.w600,
                color: p.textPrimary,
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: work.tags.map((tag) {
                return ActionChip(
                  label: Text(
                    tag,
                    style: TextStyle(
                      fontFamily: AsbTheme.fontBody,
                      fontSize: 12.5,
                      color: p.textPrimary,
                    ),
                  ),
                  backgroundColor: p.bgSurface,
                  side: BorderSide(color: p.border),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                  onPressed: () {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => CategoryScreen(
                          title: tag,
                          tagFilter: tag,
                        ),
                      ),
                    );
                  },
                );
              }).toList(),
            ),
          ],

          // Related Works
          if (related.isNotEmpty) ...[
            const SizedBox(height: 28),
            const AsbOrnamentRule(),
            const SizedBox(height: 18),
            Text(
              'آثار دیگر در ${work.categoryTitle}',
              style: TextStyle(
                fontFamily: AsbTheme.fontUi,
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: p.textPrimary,
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 298,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: related.length,
                separatorBuilder: (_, __) => const SizedBox(width: 12),
                itemBuilder: (context, index) {
                  final item = related[index];
                  return AsbBookCard(
                    work: item,
                    onTap: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => WorkDetailScreen(work: item),
                        ),
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _StatPill extends StatelessWidget {
  const _StatPill({
    required this.icon,
    required this.label,
    required this.caption,
    this.iconColor,
  });

  final IconData icon;
  final String label;
  final String caption;
  final Color? iconColor;

  @override
  Widget build(BuildContext context) {
    final p = context.asb;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: p.bgBody,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: p.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 17, color: iconColor ?? p.textSecondary),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              fontFamily: AsbTheme.fontBody,
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
              color: p.textPrimary,
            ),
          ),
          const SizedBox(width: 4),
          Text(
            caption,
            style: TextStyle(
              fontFamily: AsbTheme.fontBody,
              fontSize: 11.5,
              color: p.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}
