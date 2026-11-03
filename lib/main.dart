import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app/router.dart';
import 'app/theme.dart';
import 'data/local_store.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();

  runApp(
    ProviderScope(
      overrides: [
        localStoreProvider.overrideWithValue(SharedPrefsStore(prefs)),
      ],
      child: const TaghraApp(),
    ),
  );
}

class TaghraApp extends StatelessWidget {
  const TaghraApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'Taghra',
      theme: buildTaghraTheme(),
      routerConfig: appRouter,
    );
  }
}
