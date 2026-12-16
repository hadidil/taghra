import 'dart:io';
import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taghra/app/router.dart';
import 'package:taghra/app/device_workspace.dart';
import 'package:taghra/app/theme.dart';
import 'package:taghra/app/ui_components.dart';
import 'package:taghra/app/ux_navigation.dart';
import 'package:taghra/core/config.dart';
import 'package:taghra/data/local_store.dart';
import 'package:taghra/data/auth_repository.dart';
import 'package:taghra/data/device_workspace_repository.dart';
import 'package:taghra/data/save_coordinator.dart';
import 'package:taghra/data/seed_products.dart';
import 'package:taghra/features/cart/cart_provider.dart';
import 'package:taghra/features/account/account_screen.dart';
import 'package:taghra/features/shopping/shopping_providers.dart';
import 'package:taghra/main.dart';

void main() {
  testWidgets('password-recovery events reach Account in the new workspace router', (tester) async {
    final auth = _RecoveryAuth(); addTearDown(auth.changes.close);
    await tester.pumpWidget(DeviceWorkspace(auth: auth,
      stores: JournaledDeviceWorkspaceRepository(MemoryStore(), ''),
      app: (router) => TaghraApp(router: router)));
    await tester.pumpAndSettle();
    auth.active = true; auth.changes.add(true);
    await tester.pumpAndSettle();
    expect(find.byType(AccountScreen).hitTestable(), findsOneWidget);
    final app = tester.widget<TaghraApp>(find.byType(TaghraApp));
    expect(app.router!.routeInformationProvider.value.uri.path, '/profile/account');
  });

  testWidgets('reduced-motion navigation completes without freezing progress', (tester) async {
    final router=createAppRouter();addTearDown(router.dispose);
    await tester.pumpWidget(ProviderScope(child:MediaQuery(data:const MediaQueryData(disableAnimations:true),child:TaghraApp(router:router))));
    await tester.pumpAndSettle();router.go('/profile');await tester.pumpAndSettle();
    expect(find.text('Household, preferences and account'),findsOneWidget);
    expect(tester.widget<MaterialApp>(find.byType(MaterialApp)).themeAnimationDuration,Duration.zero);
    expect(tester.takeException(),isNull);
  });
  test('all legacy paths retain query and fragment intent', () {
    for (final route in legacyRouteLocations.entries) {
      final uri = Uri.parse(
        '${route.key}?plan=1&selection=1&purchase=receipt-1#details',
      );
      final redirected = Uri.parse(redirectLegacyLocation(uri)!);
      expect(redirected.path, route.value);
      expect(redirected.queryParameters, uri.queryParameters);
      expect(redirected.fragment, 'details');
    }
    expect(
      redirectLegacyLocation(
        Uri.parse('${AppConfig.recoveryRedirect}?code=sample-code'),
      ),
      '/profile/account',
    );
    expect(redirectLegacyLocation(Uri.parse('/profile/account')), isNull);
  });

  test('semantic palette and interactive boundaries remain high contrast', () {
    double contrast(Color a, Color b) {
      final first = a.computeLuminance();
      final second = b.computeLuminance();
      return (first > second ? first + .05 : second + .05) /
          (first > second ? second + .05 : first + .05);
    }

    for (final brightness in Brightness.values) {
      final theme = buildTaghraTheme(brightness: brightness);
      final p = theme.extension<TaghraPalette>()!;
      for (final pair in [
        (p.text, p.canvas),
        (p.textMuted, p.surface),
        (p.primary, p.onPrimary),
        (p.sage, p.onSage),
        (p.mint, p.onMint),
        (p.butter, p.onButter),
        (p.peach, p.onPeach),
        (p.danger, p.onDanger),
      ]) {
        expect(contrast(pair.$1, pair.$2), greaterThanOrEqualTo(4.5));
      }
      expect(
        contrast(p.outlineInteractive, p.surface),
        greaterThanOrEqualTo(3),
      );
      expect(theme.textTheme.bodyLarge!.fontFamily, 'Nunito Sans');
    }
  });

  testWidgets(
    'every legacy feature route resolves in the four destination shell',
    (tester) async {
      final router = createAppRouter();
      addTearDown(router.dispose);
      await tester.pumpWidget(ProviderScope(child: TaghraApp(router: router)));
      for (final route in legacyRouteLocations.entries) {
        router.go('${route.key}?plan=1&selection=1&purchase=missing');
        await tester.pumpAndSettle();
        expect(
          router.routeInformationProvider.value.uri.path,
          route.value,
          reason: route.key,
        );
        expect(find.textContaining('no routes'), findsNothing);
        expect(tester.takeException(), isNull, reason: route.key);
      }
    },
  );

  testWidgets(
    'tabs, back and full-screen shopping retain cart and active trip',
    (tester) async {
      final app = ProviderContainer(
        overrides: [localStoreProvider.overrideWithValue(MemoryStore())],
      );
      addTearDown(app.dispose);
      app.read(cartProvider.notifier).addProducts([productById('rice')]);
      app.read(activeTripProvider.notifier).start();
      app.read(activeTripProvider.notifier).toggle('rice');
      await app.read(saveCoordinatorProvider).flush();
      final tripId = app.read(activeTripProvider)!.id;
      final router = createAppRouter(initialLocation: '/list');
      addTearDown(router.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: app,
          child: TaghraApp(router: router),
        ),
      );
      await tester.pumpAndSettle();
      router.push('/shop/trip');
      await tester.pumpAndSettle();
      expect(find.byType(TaghraNavigationBar), findsNothing);
      router.pop();
      await tester.pumpAndSettle();
      expect(router.routeInformationProvider.value.uri.path, '/list');
      router.go('/profile');
      await tester.pumpAndSettle();
      router.push('/profile/account');
      await tester.pumpAndSettle();
      // A different tab retains its nested route; returning doesn't discard account.
      final shell = tester.widget<TaghraNavigationShell>(
        find.byType(TaghraNavigationShell),
      );
      shell.shell.goBranch(1);
      await tester.pumpAndSettle();
      shell.shell.goBranch(3);
      await tester.pumpAndSettle();
      expect(find.byType(AccountScreen).hitTestable(), findsOneWidget);
      expect(app.read(activeTripProvider)!.id, tripId);
      expect(app.read(activeTripProvider)!.checkedCount, 1);
      expect(app.read(cartProvider).single.productId, 'rice');
    },
  );

  testWidgets(
    'compact large-text navigation supports English, French and RTL in both themes',
    (tester) async {
      tester.view.physicalSize = const Size(320, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      for (final locale in [
        const Locale('en'),
        const Locale('fr', 'MA'),
        const Locale('ar', 'MA'),
      ]) {
        for (final mode in [ThemeMode.light, ThemeMode.dark]) {
          final router = createAppRouter(initialLocation: '/profile');
          await tester.pumpWidget(
            ProviderScope(
              child: TaghraApp(router: router, locale: locale, themeMode: mode),
            ),
          );
          await tester.pumpAndSettle();
          final context = tester.element(find.byType(TaghraNavigationBar));
          expect(
            Directionality.of(context),
            locale.languageCode == 'ar' ? TextDirection.rtl : TextDirection.ltr,
          );
          for (var index = 0; index < 4; index++) {
            final size = tester.getSize(find.byKey(ValueKey('nav-$index')));
            expect(size.width, greaterThanOrEqualTo(48));
            expect(size.height, greaterThanOrEqualTo(48));
          }
          expect(tester.takeException(), isNull, reason: '$locale $mode');
          await tester.pumpWidget(const SizedBox.shrink());
          router.dispose();
        }
      }
    },
  );

  testWidgets('wide navigation becomes a rail and preserves selection', (
    tester,
  ) async {
    final router = createAppRouter(initialLocation: '/profile');
    addTearDown(router.dispose);
    await tester.pumpWidget(ProviderScope(child: TaghraApp(router: router)));
    await tester.pumpAndSettle();
    expect(find.byType(NavigationRail), findsOneWidget);
    expect(
      tester.widget<NavigationRail>(find.byType(NavigationRail)).selectedIndex,
      3,
    );
  });

  testWidgets(
    'shared sheet honors reduced motion, keyboard space and large text',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: buildTaghraTheme(),
          home: MediaQuery(
            data: const MediaQueryData(
              disableAnimations: true,
              textScaler: TextScaler.linear(2),
              viewInsets: EdgeInsets.only(bottom: 250),
            ),
            child: Builder(
              builder: (context) => Scaffold(
                body: TaghraButton(
                  label: 'Open editor',
                  onPressed: () => showTaghraSheet<void>(
                    context: context,
                    title: 'Review item',
                    builder: (_) => const TaghraField(label: 'Quantity'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open editor'));
      await tester.pumpAndSettle();
      expect(find.text('Review item'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('capture actual Stage 1 Flutter surfaces when requested', (
    tester,
  ) async {
    if (!const bool.fromEnvironment('TAGHRA_CAPTURE_UX')) return;
    await tester.runAsync(() async {
      for (final font in {
        'Nunito Sans': 'assets/fonts/NunitoSans.ttf',
        'Noto Sans Arabic': 'assets/fonts/NotoSansArabic.ttf',
        'packages/lucide_icons_flutter/Lucide':
            'packages/lucide_icons_flutter/assets/lucide.ttf',
      }.entries) {
        await (FontLoader(
          font.key,
        )..addFont(rootBundle.load(font.value))).load();
      }
    });
    const key = ValueKey('ux-capture');
    for (final entry in [
      (
        'home-light',
        '/home',
        ThemeMode.light,
        const Locale('en'),
        const Size(390, 1000),
      ),
      (
        'profile-dark',
        '/profile',
        ThemeMode.dark,
        const Locale('en'),
        const Size(390, 1000),
      ),
      (
        'profile-arabic',
        '/profile',
        ThemeMode.light,
        const Locale('ar', 'MA'),
        const Size(390, 1000),
      ),
      (
        'profile-rail',
        '/profile',
        ThemeMode.light,
        const Locale('en'),
        const Size(1024, 800),
      ),
    ]) {
      tester.view.physicalSize = entry.$5;
      tester.view.devicePixelRatio = 1;
      final router = createAppRouter(initialLocation: entry.$2);
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: ProviderScope(
            child: TaghraApp(
              router: router,
              themeMode: entry.$3,
              locale: entry.$4,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final boundary = tester.renderObject<RenderRepaintBoundary>(
        find.byKey(key),
      );
      await tester.runAsync(() async {
        final image = await boundary.toImage();
        final data = await image.toByteData(format: ui.ImageByteFormat.png);
        image.dispose();
        final directory = Directory('docs/design/evidence');
        await directory.create(recursive: true);
        await File('${directory.path}/stage-1-${entry.$1}.png')
            .writeAsBytes(data!.buffer.asUint8List());
      });
      await tester.pumpWidget(const SizedBox.shrink());
      router.dispose();
    }
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
}

class _RecoveryAuth extends NoAuthRepository implements PasswordRecoveryRepository {
  final changes=StreamController<bool>.broadcast(sync:true);
  bool active=false;
  @override
  bool get passwordRecoveryActive=>active;
  @override
  Stream<bool> get passwordRecoveryChanges=>changes.stream;
  @override
  Future<void> requestPasswordReset(String email) async {}
  @override
  Future<void> completePasswordReset(String password) async {}
}
