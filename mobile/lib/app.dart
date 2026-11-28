import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'services/i18n_service.dart';
import 'package:go_router/go_router.dart';
import 'theme/app_theme.dart';
import 'screens/home_screen.dart';
import 'screens/composition_screen.dart';
import 'screens/history_screen.dart';
import 'screens/comparison_screen.dart';
import 'screens/profile_screen.dart';
import 'screens/settings_screen.dart';

final _router = GoRouter(
  initialLocation: '/',
  routes: [
    GoRoute(path: '/', builder: (_, __) => const HomeScreen()),
    GoRoute(
      path: '/composition',
      builder: (_, state) {
        final id = state.uri.queryParameters['id'];
        return CompositionScreen(
            measurementId: id != null ? int.tryParse(id) : null);
      },
    ),
    GoRoute(path: '/history', builder: (_, __) => const HistoryScreen()),
    GoRoute(
      path: '/comparison',
      builder: (_, state) {
        final a = state.uri.queryParameters['a'];
        final b = state.uri.queryParameters['b'];
        return ComparisonScreen(
          idA: a != null ? int.tryParse(a) : null,
          idB: b != null ? int.tryParse(b) : null,
        );
      },
    ),
    GoRoute(path: '/profile', builder: (_, __) => const ProfileScreen()),
    GoRoute(path: '/settings', builder: (_, __) => const SettingsScreen()),
  ],
);

class BioScaleApp extends StatefulWidget {
  const BioScaleApp({super.key});

  @override
  State<BioScaleApp> createState() => _BioScaleAppState();
}

class _BioScaleAppState extends State<BioScaleApp> {
  @override
  void initState() {
    super.initState();
    AppTheme.restoreMode();
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: AppTheme.mode,
      builder: (context, mode, _) {
        final dark = mode == ThemeMode.dark || (mode == ThemeMode.system && MediaQuery.platformBrightnessOf(context) == Brightness.dark);
        return ValueListenableBuilder<String>(
      valueListenable: I18nService.language,
      builder: (_, language, __) => MaterialApp.router(
      locale: Locale(language),
      supportedLocales: I18nService.languages.keys.map((code) => Locale(code)),
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      title: 'VScale',
      theme: AppTheme.build(dark),
      builder: (context, child) => Directionality(
        textDirection: language == 'he' ? TextDirection.rtl : TextDirection.ltr,
        child: child ?? const SizedBox.shrink(),
      ),
      routerConfig: _router,
      debugShowCheckedModeBanner: false,
      ),
    );
      },
    );
  }
}
