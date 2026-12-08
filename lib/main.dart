import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'core/config/app_config.dart';
import 'core/theme/asb_theme.dart';
import 'core/theme/asb_tokens.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Supabase.initialize(
    url: AppConfig.supabaseUrl,
    publishableKey: AppConfig.supabaseAnonKey,
  );
  runApp(const ProviderScope(child: AsbpubApp()));
}

class AsbpubApp extends StatelessWidget {
  const AsbpubApp({super.key});

  @override
  Widget build(BuildContext context) {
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
      themeMode: ThemeMode.light,
      home: const _BootstrapScreen(),
    );
  }
}

class _BootstrapScreen extends StatelessWidget {
  const _BootstrapScreen();

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    return Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Image.asset(
              'assets/images/app-icon-192.png',
              width: 72,
              height: 72,
            ),
            const SizedBox(height: 16),
            Text(
              'نشر اسب',
              style: Theme.of(context).textTheme.displayLarge?.copyWith(
                    fontSize: 30,
                  ),
            ),
            const SizedBox(height: 8),
            Text(
              'سر در پی افق‌ها',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: palette.foldForeground,
                    fontFamily: AsbFonts.ui,
                  ),
            ),
          ],
        ),
      ),
    );
  }
}
