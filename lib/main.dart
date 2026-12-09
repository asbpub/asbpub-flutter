import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'core/config/app_config.dart';
import 'core/router/app_router.dart';
import 'core/theme/asb_theme.dart';
import 'core/theme/asb_tokens.dart';
import 'core/theme/theme_controller.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  ThemeMode initialThemeMode = ThemeMode.system;
  try {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString('asb_theme_mode');
    if (saved == 'dark') {
      initialThemeMode = ThemeMode.dark;
    } else if (saved == 'light') {
      initialThemeMode = ThemeMode.light;
    }
  } catch (_) {}

  await Supabase.initialize(
    url: AppConfig.supabaseUrl,
    publishableKey: AppConfig.supabaseAnonKey,
  );
  runApp(
    ProviderScope(
      overrides: [
        initialThemeModeProvider.overrideWithValue(initialThemeMode),
      ],
      child: const AsbpubApp(),
    ),
  );
}

class AsbpubApp extends ConsumerWidget {
  const AsbpubApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(appRouterProvider);
    final themeMode = ref.watch(themeModeProvider);
    final readerOverride = ref.watch(readerBarColorOverrideProvider);
    final platformDark =
        MediaQuery.platformBrightnessOf(context) == Brightness.dark;
    final isDark = themeMode == ThemeMode.dark ||
        (themeMode == ThemeMode.system && platformDark);

    // Every non-reader route shows the persistent surface bottom navigation bar,
    // so Android's system nav bar always blends with #FBF8F0 / #1E1E1E (or the
    // active reader paper surface inside ReaderScreen).
    final effectiveStatusBg =
        readerOverride ?? (isDark ? AsbColors.darkBody : AsbColors.lightBody);
    final effectiveNavBg =
        readerOverride ?? (isDark ? AsbColors.darkSurface : AsbColors.lightSurface);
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
