import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app/device_workspace.dart';
import 'app/persistence_frame.dart';
import 'app/router.dart';
import 'app/theme.dart';
import 'core/config.dart';
import 'data/auth_repository.dart';
import 'data/device_workspace_repository.dart';
import 'data/local_store.dart';
import 'data/supabase_auth_repository.dart';
import 'data/supabase_grocery_repository.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  final client = AppConfig.hasSupabase
      ? (await Supabase.initialize(
          url: AppConfig.supabaseUrl,
          publishableKey: AppConfig.supabaseKey,
          debug: false,
        )).client
      : null;

  runApp(
    DeviceWorkspace(
      auth: client == null
          ? NoAuthRepository()
          : SupabaseAuthRepository(client),
      stores: JournaledDeviceWorkspaceRepository(
        SharedPrefsStore(prefs),
        AppConfig.supabaseUrl,
      ),
      catalog: client == null ? null : SupabaseCatalogRepository(client),
      householdFor: client == null
          ? null
          : (accountId) => SupabaseHouseholdRepository(
              client,
              AppConfig.supabaseKey,
              accountId: accountId,
            ),
      app: (router) => TaghraApp(router: router),
    ),
  );
}

class TaghraApp extends StatelessWidget {
  const TaghraApp({
    super.key,
    this.router,
    this.locale,
    this.themeMode = ThemeMode.system,
  });

  final GoRouter? router;
  final Locale? locale;
  final ThemeMode themeMode;

  @override
  Widget build(BuildContext context) {
    final activeRouter = router ?? appRouter;
    return MaterialApp.router(
      title: 'Taghra',
      theme: buildTaghraTheme(),
      darkTheme: buildTaghraTheme(brightness: Brightness.dark),
      themeMode: themeMode,
      themeAnimationDuration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : kThemeAnimationDuration,
      locale: locale,
      supportedLocales: const [Locale('en'), Locale('fr'), Locale('ar')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      routerConfig: activeRouter,
      builder: (context, child) => PersistenceFrame(
        onHistory: () => activeRouter.go('/expenses/history'),
        child: child ?? const SizedBox.shrink(),
      ),
    );
  }
}
