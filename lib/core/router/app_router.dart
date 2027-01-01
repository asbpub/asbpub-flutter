import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/catalog/categories_screen.dart';
import '../../features/catalog/category_archive_screen.dart';
import '../../features/catalog/creators_screen.dart';
import '../../features/catalog/magazine_archive_screen.dart';
import '../../features/catalog/series_screen.dart';
import '../../features/catalog/tag_archive_screen.dart';
import '../../features/catalog/tags_directory_screen.dart';
import '../../features/gift/gift_redeem_screen.dart';
import '../../features/notifications/notifications_screen.dart';
import '../../features/home/home_screen.dart';
import '../../features/library/library_tab_screen.dart';
import '../../features/pages/info_pages_screen.dart';
import '../../features/profile/profile_tab_screen.dart';
import '../../features/reader/reader_screen.dart';
import '../../features/search/search_screen.dart';
import '../../features/shell/desktop_top_bar.dart';
import '../../features/shell/main_shell.dart';
import '../../features/work/custom_landing_screen.dart';
import '../../features/work/preorder_screen.dart';
import '../../features/work/work_detail_screen.dart';
import '../../core/models/preorder_model.dart';
import '../../shared/widgets/asb_icons.dart';
import '../models/work_summary.dart';
import '../services/app_link_handler.dart';
import '../theme/asb_tokens.dart';

final _rootNavigatorKey = GlobalKey<NavigatorState>(debugLabel: 'root');
final _shellNavigatorKey = GlobalKey<NavigatorState>(debugLabel: 'shell');

GoRouter createAsbRouter({String initialLocation = '/'}) {
  return GoRouter(
    navigatorKey: _rootNavigatorKey,
    initialLocation: initialLocation,
    redirect: (context, state) {
      final uri = state.uri;
      if (uri.hasScheme && (uri.scheme == 'https' || uri.scheme == 'http')) {
        return AsbAppLinkHandler.resolveUri(uri)?.routePath ?? '/';
      }
      if (uri.path == '/main' || uri.path.startsWith('/main/')) {
        final resolved = AsbAppLinkHandler.resolveUri(
          Uri.https('www.asbpub.org', uri.path, uri.queryParameters),
        );
        if (resolved != null) return resolved.routePath;
      }
      if (uri.path == '/library' &&
          (uri.queryParameters['gift'] ?? '').trim().isNotEmpty) {
        return '/gift/${Uri.encodeComponent(uri.queryParameters['gift']!.trim())}';
      }
      return null;
    },
    errorBuilder: (context, state) => const AsbPersistentShell(
      location: '/',
      child: _AsbNotFoundView(),
    ),
    routes: [
      ShellRoute(
        navigatorKey: _shellNavigatorKey,
        builder: (context, state, child) => AsbPersistentShell(
          location: state.uri.path,
          child: child,
        ),
        routes: [
          StatefulShellRoute.indexedStack(
            builder: (context, state, navigationShell) {
              return MainShell(navigationShell: navigationShell);
            },
            branches: [
              StatefulShellBranch(
                routes: [
                  GoRoute(
                    path: '/',
                    builder: (_, _) => const HomeScreen(),
                  ),
                ],
              ),
              StatefulShellBranch(
                routes: [
                  GoRoute(
                    path: '/categories',
                    builder: (_, _) => const CategoriesScreen(),
                  ),
                ],
              ),
              StatefulShellBranch(
                routes: [
                  GoRoute(
                    path: '/search',
                    builder: (_, _) => const SearchScreen(),
                  ),
                ],
              ),
              StatefulShellBranch(
                routes: [
                  GoRoute(
                    path: '/library',
                    builder: (_, state) => LibraryTabScreen(
                      initialViewParam: state.uri.queryParameters['view'],
                    ),
                  ),
                ],
              ),
              StatefulShellBranch(
                routes: [
                  GoRoute(
                    path: '/profile',
                    builder: (_, _) => const ProfileTabScreen(),
                  ),
                ],
              ),
            ],
          ),
          GoRoute(
            path: '/latest',
            parentNavigatorKey: _shellNavigatorKey,
            builder: (_, _) => const CategoryArchiveScreen(categorySlug: 'latest'),
          ),
          GoRoute(
            path: '/category/:slug',
            parentNavigatorKey: _shellNavigatorKey,
            builder: (context, state) {
              final slug = state.pathParameters['slug'] ?? '';
              if (slug == 'magazine') {
                return const MagazineArchiveScreen();
              }
              return CategoryArchiveScreen(categorySlug: slug);
            },
          ),
          GoRoute(
            path: '/magazine',
            parentNavigatorKey: _shellNavigatorKey,
            builder: (_, _) => const MagazineArchiveScreen(),
          ),
          for (final sectionSlug in const [
            'short-story',
            'flash-fiction',
            'novelette',
            'novel',
            'non-fiction',
          ])
            GoRoute(
              path: '/$sectionSlug',
              parentNavigatorKey: _shellNavigatorKey,
              builder: (_, _) => CategoryArchiveScreen(categorySlug: sectionSlug),
            ),
          GoRoute(
            path: '/series/:slug',
            parentNavigatorKey: _shellNavigatorKey,
            builder: (context, state) => SeriesScreen(
              seriesSlug: state.pathParameters['slug'] ?? '',
              bypassCustomLanding:
                  state.uri.queryParameters['standard'] == '1',
            ),
          ),
          GoRoute(
            path: '/notifications',
            parentNavigatorKey: _shellNavigatorKey,
            builder: (_, _) => const NotificationsScreen(),
          ),
          GoRoute(
            path: '/tags',
            parentNavigatorKey: _shellNavigatorKey,
            builder: (_, _) => const TagsDirectoryScreen(),
          ),
          GoRoute(
            path: '/tags/:tag',
            parentNavigatorKey: _shellNavigatorKey,
            builder: (context, state) {
              final raw = state.pathParameters['tag'] ?? '';
              var decoded = raw;
              try {
                decoded = Uri.decodeComponent(raw);
              } catch (_) {}
              return TagArchiveScreen(tag: decoded);
            },
          ),
          GoRoute(
            path: '/creators',
            parentNavigatorKey: _shellNavigatorKey,
            builder: (_, _) => const CreatorsDirectoryScreen(),
          ),
          GoRoute(
            path: '/creators/:slug',
            parentNavigatorKey: _shellNavigatorKey,
            builder: (context, state) => CreatorProfileScreen(
              creatorSlug: state.pathParameters['slug'] ?? '',
            ),
          ),
          GoRoute(
            path: '/about',
            parentNavigatorKey: _shellNavigatorKey,
            builder: (_, _) =>
                const AsbInfoPageScreen(kind: AsbInfoPageKind.about),
          ),
          GoRoute(
            path: '/collab',
            parentNavigatorKey: _shellNavigatorKey,
            builder: (_, _) =>
                const AsbInfoPageScreen(kind: AsbInfoPageKind.collab),
          ),
          GoRoute(
            path: '/support',
            parentNavigatorKey: _shellNavigatorKey,
            builder: (_, _) =>
                const AsbInfoPageScreen(kind: AsbInfoPageKind.support),
          ),
          GoRoute(
            path: '/privacy',
            parentNavigatorKey: _shellNavigatorKey,
            builder: (_, _) =>
                const AsbInfoPageScreen(kind: AsbInfoPageKind.privacy),
          ),
          GoRoute(
            path: '/terms',
            parentNavigatorKey: _shellNavigatorKey,
            builder: (_, _) =>
                const AsbInfoPageScreen(kind: AsbInfoPageKind.terms),
          ),
          GoRoute(
            path: '/contact',
            parentNavigatorKey: _shellNavigatorKey,
            builder: (_, _) => const ContactPageScreen(),
          ),
          GoRoute(
            path: '/gift',
            parentNavigatorKey: _shellNavigatorKey,
            builder: (_, _) => const GiftRedeemScreen(),
          ),
          GoRoute(
            path: '/gift/:code',
            parentNavigatorKey: _shellNavigatorKey,
            builder: (context, state) => GiftRedeemScreen(
              initialCode: state.pathParameters['code'],
            ),
          ),
          GoRoute(
            path: '/landing',
            parentNavigatorKey: _shellNavigatorKey,
            builder: (context, state) {
              final args = state.extra is AsbCustomLandingArgs
                  ? state.extra as AsbCustomLandingArgs
                  : AsbCustomLandingArgs(
                      url: state.uri.queryParameters['url'] ?? '',
                      title: state.uri.queryParameters['title'] ?? '',
                      fallbackRoute:
                          state.uri.queryParameters['fallback'] ?? '',
                      slug: state.uri.queryParameters['slug'] ?? '',
                    );
              return CustomLandingScreen(args: args);
            },
          ),
          GoRoute(
            path: '/preorder/:slug',
            parentNavigatorKey: _shellNavigatorKey,
            builder: (context, state) => PreorderScreen(
              slug: state.pathParameters['slug'] ?? '',
              initialItem: state.extra is PreorderItem
                  ? state.extra as PreorderItem
                  : null,
              bypassCustomLanding:
                  state.uri.queryParameters['standard'] == '1',
            ),
          ),
          GoRoute(
            path: '/work/:slug',
            parentNavigatorKey: _shellNavigatorKey,
            builder: (context, state) {
              final slug = state.pathParameters['slug'] ?? '';
              final scrollToComments =
                  state.uri.queryParameters['section'] == 'comments' ||
                      state.uri.fragment == 'comments';
              return WorkDetailScreen(
                key: ValueKey('work-$slug'),
                slug: slug,
                initialWork: state.extra is WorkSummary
                    ? state.extra as WorkSummary
                    : null,
                scrollToComments: scrollToComments,
                bypassCustomLanding:
                    state.uri.queryParameters['standard'] == '1',
              );
            },
          ),
          // App Links compatibility for canonical site work URLs: /:section/:creator/:slug
          GoRoute(
            path: '/:section/:creator/:slug',
            parentNavigatorKey: _shellNavigatorKey,
            builder: (context, state) {
              final slug = state.pathParameters['slug'] ?? '';
              final scrollToComments =
                  state.uri.queryParameters['section'] == 'comments' ||
                      state.uri.fragment == 'comments';
              return WorkDetailScreen(
                key: ValueKey('work-$slug'),
                slug: slug,
                scrollToComments: scrollToComments,
                bypassCustomLanding:
                    state.uri.queryParameters['standard'] == '1',
              );
            },
          ),
        ],
      ),
      // Reader intentionally runs full-screen without the bottom navigation bar.
      GoRoute(
        path: '/reader/:slug',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => ReaderScreen(
          slug: state.pathParameters['slug'] ?? '',
          initialWork: state.extra is WorkSummary
              ? state.extra as WorkSummary
              : null,
        ),
      ),
    ],
  );
}

final appRouterProvider = Provider<GoRouter>((ref) => createAsbRouter());

class _AsbNotFoundView extends StatelessWidget {
  const _AsbNotFoundView();

  @override
  Widget build(BuildContext context) {
    final p = context.asb;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Center(
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            24,
            32 + asbDesktopHeaderTopInset(context),
            24,
            AsbSpacing.screenBottomClearance,
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 380),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  '۴۰۴',
                  style: TextStyle(
                    fontFamily: AsbFonts.display,
                    fontSize: 48,
                    fontWeight: FontWeight.w700,
                    color: AsbColors.ochre,
                    height: 1.1,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  'این صفحه پیدا نشد',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: AsbFonts.display,
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                    color: p.textPrimary,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  'نشانیِ درخواستی در برنامه‌ی نشر اسب یافت نشد یا تغییر کرده‌است.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: AsbFonts.primary,
                    fontSize: 14.5,
                    height: 1.9,
                    color: p.textSecondary,
                  ),
                ),
                const SizedBox(height: 24),
                Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  alignment: WrapAlignment.center,
                  children: [
                    ElevatedButton.icon(
                      onPressed: () => context.go('/'),
                      icon: const AsbSvgIcon(
                        AsbIcons.homeOutline,
                        size: 18,
                        color: Colors.white,
                      ),
                      label: const Text('بازگشت به خانه'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => context.go('/library'),
                      icon: AsbSvgIcon(
                        AsbIcons.libraryBooks,
                        size: 18,
                        color: p.textPrimary,
                      ),
                      label: const Text('رفتن به کتاب‌خانه'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
