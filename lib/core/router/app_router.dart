import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/catalog/categories_screen.dart';
import '../../features/catalog/category_archive_screen.dart';
import '../../features/catalog/creators_screen.dart';
import '../../features/catalog/magazine_archive_screen.dart';
import '../../features/catalog/series_screen.dart';
import '../../features/gift/gift_redeem_screen.dart';
import '../../features/home/home_screen.dart';
import '../../features/library/library_tab_screen.dart';
import '../../features/pages/info_pages_screen.dart';
import '../../features/profile/profile_tab_screen.dart';
import '../../features/reader/reader_screen.dart';
import '../../features/search/search_screen.dart';
import '../../features/shell/main_shell.dart';
import '../../features/work/preorder_screen.dart';
import '../../features/work/work_detail_screen.dart';
import '../../core/models/preorder_model.dart';
import '../models/work_summary.dart';

final _rootNavigatorKey = GlobalKey<NavigatorState>(debugLabel: 'root');
final _shellNavigatorKey = GlobalKey<NavigatorState>(debugLabel: 'shell');

GoRouter createAsbRouter() {
  return GoRouter(
    navigatorKey: _rootNavigatorKey,
    initialLocation: '/',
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
            ),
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
            path: '/preorder/:slug',
            parentNavigatorKey: _shellNavigatorKey,
            builder: (context, state) => PreorderScreen(
              slug: state.pathParameters['slug'] ?? '',
              initialItem: state.extra is PreorderItem
                  ? state.extra as PreorderItem
                  : null,
            ),
          ),
          GoRoute(
            path: '/work/:slug',
            parentNavigatorKey: _shellNavigatorKey,
            builder: (context, state) {
              final slug = state.pathParameters['slug'] ?? '';
              return WorkDetailScreen(
                key: ValueKey('work-$slug'),
                slug: slug,
                initialWork: state.extra is WorkSummary
                    ? state.extra as WorkSummary
                    : null,
              );
            },
          ),
          // App Links compatibility for canonical site work URLs: /:section/:creator/:slug
          GoRoute(
            path: '/:section/:creator/:slug',
            parentNavigatorKey: _shellNavigatorKey,
            builder: (context, state) {
              final slug = state.pathParameters['slug'] ?? '';
              return WorkDetailScreen(
                key: ValueKey('work-$slug'),
                slug: slug,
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
