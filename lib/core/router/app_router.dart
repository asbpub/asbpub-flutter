import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/catalog/categories_screen.dart';
import '../../features/catalog/category_archive_screen.dart';
import '../../features/catalog/creators_screen.dart';
import '../../features/catalog/series_screen.dart';
import '../../features/gift/gift_redeem_screen.dart';
import '../../features/home/home_screen.dart';
import '../../features/library/library_tab_screen.dart';
import '../../features/pages/info_pages_screen.dart';
import '../../features/profile/profile_tab_screen.dart';
import '../../features/reader/reader_screen.dart';
import '../../features/search/search_screen.dart';
import '../../features/shell/main_shell.dart';
import '../../features/work/work_detail_screen.dart';
import '../models/work_summary.dart';

final _rootNavigatorKey = GlobalKey<NavigatorState>(debugLabel: 'root');

GoRouter createAsbRouter() {
  return GoRouter(
    navigatorKey: _rootNavigatorKey,
    initialLocation: '/',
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
                builder: (_, _) => const LibraryTabScreen(),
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
        path: '/category/:slug',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => CategoryArchiveScreen(
          categorySlug: state.pathParameters['slug'] ?? '',
        ),
      ),
      for (final sectionSlug in const [
        'short-story',
        'flash-fiction',
        'novelette',
        'novel',
        'non-fiction',
        'magazine',
      ])
        GoRoute(
          path: '/$sectionSlug',
          parentNavigatorKey: _rootNavigatorKey,
          builder: (_, _) => CategoryArchiveScreen(categorySlug: sectionSlug),
        ),
      GoRoute(
        path: '/series/:slug',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => SeriesScreen(
          seriesSlug: state.pathParameters['slug'] ?? '',
        ),
      ),
      GoRoute(
        path: '/creators',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (_, _) => const CreatorsDirectoryScreen(),
      ),
      GoRoute(
        path: '/creators/:slug',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => CreatorProfileScreen(
          creatorSlug: state.pathParameters['slug'] ?? '',
        ),
      ),
      GoRoute(
        path: '/about',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (_, _) => const AsbInfoPageScreen(kind: AsbInfoPageKind.about),
      ),
      GoRoute(
        path: '/collab',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (_, _) =>
            const AsbInfoPageScreen(kind: AsbInfoPageKind.collab),
      ),
      GoRoute(
        path: '/support',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (_, _) =>
            const AsbInfoPageScreen(kind: AsbInfoPageKind.support),
      ),
      GoRoute(
        path: '/privacy',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (_, _) =>
            const AsbInfoPageScreen(kind: AsbInfoPageKind.privacy),
      ),
      GoRoute(
        path: '/contact',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (_, _) => const ContactPageScreen(),
      ),
      GoRoute(
        path: '/gift',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (_, _) => const GiftRedeemScreen(),
      ),
      GoRoute(
        path: '/gift/:code',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => GiftRedeemScreen(
          initialCode: state.pathParameters['code'],
        ),
      ),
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
      GoRoute(
        path: '/work/:slug',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => WorkDetailScreen(
          slug: state.pathParameters['slug'] ?? '',
          initialWork: state.extra is WorkSummary
              ? state.extra as WorkSummary
              : null,
        ),
      ),
      // App Links compatibility for canonical site work URLs: /:section/:creator/:slug
      GoRoute(
        path: '/:section/:creator/:slug',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => WorkDetailScreen(
          slug: state.pathParameters['slug'] ?? '',
        ),
      ),
    ],
  );
}

final appRouterProvider = Provider<GoRouter>((ref) => createAsbRouter());
