import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app/router.dart';
import 'app/theme.dart';

void main() => runApp(const ProviderScope(child: TaghraApp()));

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
