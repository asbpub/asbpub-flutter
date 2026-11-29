import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';

import 'core/theme/asb_theme.dart';
import 'data/providers/catalog_provider.dart';
import 'features/shell/main_shell.dart';

/// Root MaterialApp configured with Persian (fa-IR) localization, RTL layout,
/// and Light/Dark Asb Publishing themes.
class AsbPubApp extends StatelessWidget {
  const AsbPubApp({
    super.key,
    required this.themeController,
    required this.catalogProvider,
  });

  final ThemeController themeController;
  final CatalogProvider catalogProvider;

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<ThemeController>.value(value: themeController),
        ChangeNotifierProvider<CatalogProvider>.value(value: catalogProvider),
      ],
      child: Consumer<ThemeController>(
        builder: (context, theme, _) {
          return MaterialApp(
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
            themeMode: theme.themeMode,
            builder: (context, child) {
              return Directionality(
                textDirection: TextDirection.rtl,
                child: child ?? const SizedBox.shrink(),
              );
            },
            home: const MainShell(),
          );
        },
      ),
    );
  }
}
