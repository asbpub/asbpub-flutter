import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'core/config/app_config.dart';
import 'core/router/app_router.dart';
import 'core/theme/asb_theme.dart';
import 'core/theme/asb_tokens.dart';
import 'core/theme/theme_controller.dart';

const _kShellPaths = <String>{
  '/',
  '/categories',
  '/search',
  '/library',
  '/profile',
};

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Supabase.initialize(
    url: AppConfig.supabaseUrl,
    publishableKey: AppConfig.supabaseAnonKey,
  );
  runApp(const ProviderScope(child: AsbpubApp()));
}

class AsbpubApp extends ConsumerStatefulWidget {
  const AsbpubApp({super.key});

  @override
  ConsumerState<AsbpubApp> createState() => _AsbpubAppState();
}

class _AsbpubAppState extends ConsumerState<AsbpubApp> {
  GoRouter? _listenedRouter;
  String _currentPath = '/';

  String _resolvePath(GoRouter router) {
    final configPath = router.routerDelegate.currentConfiguration.uri.path;
    if (configPath.isNotEmpty) return configPath;
    final infoPath = router.routeInformationProvider.value.uri.path;
    return infoPath.isNotEmpty ? infoPath : '/';
  }

  void _attachRouterListener(GoRouter router) {
    if (_listenedRouter == router) return;
    _listenedRouter?.routerDelegate.removeListener(_onRouteChanged);
    _listenedRouter = router;
    _currentPath = _resolvePath(router);
    router.routerDelegate.addListener(_onRouteChanged);
  }

  void _onRouteChanged() {
    final router = _listenedRouter;
    if (router == null) return;
    final nextPath = _resolvePath(router);
    if (nextPath != _currentPath && mounted) {
      setState(() => _currentPath = nextPath);
    }
  }

  @override
  void dispose() {
    _listenedRouter?.routerDelegate.removeListener(_onRouteChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final router = ref.watch(appRouterProvider);
    _attachRouterListener(router);

    final themeMode = ref.watch(themeModeProvider);
    final readerOverride = ref.watch(readerBarColorOverrideProvider);
    final platformDark =
        MediaQuery.platformBrightnessOf(context) == Brightness.dark;
    final isDark = themeMode == ThemeMode.dark ||
        (themeMode == ThemeMode.system && platformDark);

    final isShellRoute = _kShellPaths.contains(_currentPath);
    final effectiveStatusBg =
        readerOverride ?? (isDark ? AsbColors.darkBody : AsbColors.lightBody);
    final effectiveNavBg = readerOverride ??
        (isShellRoute
            ? (isDark ? AsbColors.darkSurface : AsbColors.lightSurface)
            : (isDark ? AsbColors.darkBody : AsbColors.lightBody));
    final darkStatusIcons = effectiveStatusBg.computeLuminance() > 0.5;
    final darkNavIcons = effectiveNavBg.computeLuminance() > 0.5;

    final overlay = AsbTheme.overlayStyleFor(
      effectiveStatusBg,
      navBarColor: effectiveNavBg,
      darkIcons: darkStatusIcons,
      darkNavIcons: darkNavIcons,
    );
    AsbTheme.applySystemBars(
      effectiveStatusBg,
      navBarColor: effectiveNavBg,
      darkIcons: darkStatusIcons,
      darkNavIcons: darkNavIcons,
    );

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: overlay,
      child: MaterialApp.router(
        title: 'نشر اسب',
        debugShowCheckedModeBanner: false,
        locale: const Locale('fa', 'IR'),
        supportedLocales: const [Locale('fa', 'IR')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        theme: AsbTheme.light(),
        darkTheme: AsbTheme.dark(),
        themeMode: themeMode,
        routerConfig: router,
        builder: (context, child) => ColoredBox(
          color: effectiveNavBg,
          child: SafeArea(
            top: false,
            bottom: true,
            child: child ?? const SizedBox.shrink(),
          ),
        ),
      ),
    );
  }
}
