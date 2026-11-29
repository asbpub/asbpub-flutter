import 'package:flutter/material.dart';

import 'app.dart';
import 'core/theme/asb_theme.dart';
import 'data/providers/catalog_provider.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final themeController = ThemeController();
  await themeController.loadSavedTheme();

  final catalogProvider = CatalogProvider();
  // Kick off bundled + live catalog load without blocking first frame.
  catalogProvider.initialize();

  runApp(
    AsbPubApp(
      themeController: themeController,
      catalogProvider: catalogProvider,
    ),
  );
}
