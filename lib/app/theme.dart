import 'package:flutter/material.dart';

/// Legacy names retained for existing screens during staged migration.
class TaghraColors {
  static const background = Color(0xFFFFF9F2);
  static const sage = Color(0xFF3B5834);
  static const charcoal = Color(0xFF222923);
  static const card = Color(0xFFFFFDFA);
  static const border = Color(0xFFE4D9C8);
}

class TaghraPalette extends ThemeExtension<TaghraPalette> {
  const TaghraPalette(this.colors);
  final Map<String, Color> colors;
  factory TaghraPalette.forBrightness(Brightness brightness) => TaghraPalette({
    for (final role in _roles.entries)
      role.key: Color(role.value[brightness == Brightness.dark ? 1 : 0]),
  });
  static const _roles = {
    'canvas': [0xFFFFF9F2, 0xFF1D251F],
    'surface': [0xFFFFFDFA, 0xFF252F27],
    'surfaceSubtle': [0xFFF7EFE4, 0xFF2C382F],
    'text': [0xFF222923, 0xFFF4F1E9],
    'textMuted': [0xFF4B574C, 0xFFBDC9BD],
    'outlineSubtle': [0xFFE4D9C8, 0xFF465347],
    'outlineInteractive': [0xFF796F61, 0xFFAA9D8D],
    'primary': [0xFF3B5834, 0xFFC3DEAD],
    'onPrimary': [0xFFFFFFFF, 0xFF1E2D20],
    'sage': [0xFFD6E6D1, 0xFF344635],
    'onSage': [0xFF3B5834, 0xFFE4EDD9],
    'mint': [0xFFDCEBE1, 0xFF263F35],
    'onMint': [0xFF3C6454, 0xFFC1E7D3],
    'butter': [0xFFFFF2C7, 0xFF493A21],
    'onButter': [0xFF674600, 0xFFFFE4A1],
    'peach': [0xFFFFD6C8, 0xFF502F26],
    'onPeach': [0xFF774632, 0xFFFFD1BB],
    'danger': [0xFFFCE8E5, 0xFF512E2B],
    'onDanger': [0xFF8C302C, 0xFFFFD1CC],
    'focus': [0xFF215943, 0xFFB9E7CE],
    'featureWash': [0xFFEDF2D9, 0xFF394938],
    'featureEnd': [0xFFBDD7B7, 0xFF355041],
    'chartFill': [0xFFF6E6A6, 0xFF7B6740],
    'chartStroke': [0xFF3B5834, 0xFFC3DEAD],
  };
  Color get canvas => colors['canvas']!;
  Color get surface => colors['surface']!;
  Color get surfaceSubtle => colors['surfaceSubtle']!;
  Color get text => colors['text']!;
  Color get textMuted => colors['textMuted']!;
  Color get outlineSubtle => colors['outlineSubtle']!;
  Color get outlineInteractive => colors['outlineInteractive']!;
  Color get primary => colors['primary']!;
  Color get onPrimary => colors['onPrimary']!;
  Color get sage => colors['sage']!;
  Color get onSage => colors['onSage']!;
  Color get mint => colors['mint']!;
  Color get onMint => colors['onMint']!;
  Color get butter => colors['butter']!;
  Color get onButter => colors['onButter']!;
  Color get peach => colors['peach']!;
  Color get onPeach => colors['onPeach']!;
  Color get danger => colors['danger']!;
  Color get onDanger => colors['onDanger']!;
  Color get focus => colors['focus']!;
  Color get featureWash => colors['featureWash']!;
  Color get featureEnd => colors['featureEnd']!;
  Color get chartFill => colors['chartFill']!;
  Color get chartStroke => colors['chartStroke']!;
  @override
  TaghraPalette copyWith({Map<String, Color>? colors}) =>
      TaghraPalette(Map.unmodifiable({...this.colors, ...?colors}));
  @override
  TaghraPalette lerp(covariant TaghraPalette? other, double t) => other == null
      ? this
      : TaghraPalette({
          for (final role in colors.keys)
            role: Color.lerp(colors[role], other.colors[role], t)!,
        });
}

extension TaghraThemeContext on BuildContext {
  TaghraPalette get palette =>
      Theme.of(this).extension<TaghraPalette>() ??
      TaghraPalette.forBrightness(Theme.of(this).brightness);
}

class TaghraSpacing {
  static const steps = [4.0, 8.0, 12.0, 16.0, 20.0, 24.0, 32.0, 40.0, 48.0];
  static double screenInset(double width) => width < 360
      ? 16
      : width < 600
      ? 20
      : 32;
  static const formWidth = 640.0;
  static const expandedWidth = 1120.0;
}

ThemeData buildTaghraTheme({Brightness brightness = Brightness.light}) {
  final p = TaghraPalette.forBrightness(brightness);
  final scheme =
      ColorScheme.fromSeed(
        seedColor: p.primary,
        brightness: brightness,
      ).copyWith(
        primary: p.primary,
        onPrimary: p.onPrimary,
        primaryContainer: p.sage,
        onPrimaryContainer: p.onSage,
        secondary: p.onMint,
        onSecondary: p.mint,
        secondaryContainer: p.mint,
        onSecondaryContainer: p.onMint,
        tertiary: p.onPeach,
        onTertiary: p.peach,
        tertiaryContainer: p.butter,
        onTertiaryContainer: p.onButter,
        surface: p.surface,
        onSurface: p.text,
        onSurfaceVariant: p.textMuted,
        surfaceContainerLowest: p.canvas,
        surfaceContainerLow: p.surface,
        surfaceContainer: p.surfaceSubtle,
        surfaceContainerHigh: p.surfaceSubtle,
        surfaceContainerHighest: p.surfaceSubtle,
        outline: p.outlineInteractive,
        outlineVariant: p.outlineSubtle,
        error: p.onDanger,
        onError: p.danger,
        errorContainer: p.danger,
        onErrorContainer: p.onDanger,
      );
  TextStyle type(double size, double line, FontWeight weight) => TextStyle(
    fontSize: size,
    height: line / size,
    fontWeight: weight,
    fontFeatures: const [FontFeature.tabularFigures()],
  );
  final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(16));
  final button = ButtonStyle(
    minimumSize: const WidgetStatePropertyAll(Size(48, 52)),
    padding: const WidgetStatePropertyAll(
      EdgeInsetsDirectional.fromSTEB(16, 12, 16, 12),
    ),
    shape: WidgetStatePropertyAll(shape),
    overlayColor: WidgetStateProperty.resolveWith(
      (states) => states.contains(WidgetState.focused)
          ? p.focus.withValues(alpha: .16)
          : null,
    ),
  );
  final border = OutlineInputBorder(
    borderRadius: BorderRadius.circular(12),
    borderSide: BorderSide(color: p.outlineInteractive),
  );
  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: scheme,
    extensions: [p],
    fontFamily: 'Nunito Sans',
    fontFamilyFallback: const ['Noto Sans Arabic'],
    textTheme: TextTheme(
      displayLarge: type(32, 38, FontWeight.w800),
      headlineLarge: type(32, 38, FontWeight.w800),
      headlineMedium: type(26, 32, FontWeight.w700),
      headlineSmall: type(20, 26, FontWeight.w700),
      titleLarge: type(26, 32, FontWeight.w700),
      titleMedium: type(17, 23, FontWeight.w700),
      titleSmall: type(15, 21, FontWeight.w600),
      bodyLarge: type(16, 24, FontWeight.w400),
      bodyMedium: type(16, 24, FontWeight.w400),
      bodySmall: type(13, 18, FontWeight.w500),
      labelLarge: type(14, 20, FontWeight.w700),
      labelMedium: type(14, 20, FontWeight.w700),
      labelSmall: type(13, 18, FontWeight.w500),
    ),
    scaffoldBackgroundColor: p.canvas,
    canvasColor: p.canvas,
    focusColor: p.focus.withValues(alpha: .16),
    visualDensity: VisualDensity.standard,
    materialTapTargetSize: MaterialTapTargetSize.padded,
    cardTheme: CardThemeData(
      color: p.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shape: shape.copyWith(side: BorderSide(color: p.outlineSubtle)),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: p.canvas,
      foregroundColor: p.text,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      centerTitle: false,
      titleTextStyle: type(
        26,
        32,
        FontWeight.w700,
      ).copyWith(color: p.text, fontFamily: 'Nunito Sans'),
    ),
    filledButtonTheme: FilledButtonThemeData(style: button),
    outlinedButtonTheme: OutlinedButtonThemeData(style: button),
    textButtonTheme: TextButtonThemeData(style: button),
    iconButtonTheme: const IconButtonThemeData(
      style: ButtonStyle(minimumSize: WidgetStatePropertyAll(Size(48, 48))),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: p.surface,
      border: border,
      enabledBorder: border,
      focusedBorder: border.copyWith(
        borderSide: BorderSide(color: p.focus, width: 2),
      ),
      errorBorder: border.copyWith(borderSide: BorderSide(color: p.onDanger)),
      contentPadding: const EdgeInsetsDirectional.fromSTEB(16, 16, 16, 16),
      constraints: const BoxConstraints(minHeight: 56),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: p.surface,
      indicatorColor: p.sage,
    ),
    navigationRailTheme: NavigationRailThemeData(
      backgroundColor: p.surface,
      indicatorColor: p.sage,
      selectedIconTheme: IconThemeData(color: p.onSage),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: p.surface,
      surfaceTintColor: Colors.transparent,
      showDragHandle: true,
      constraints: const BoxConstraints(maxWidth: 560),
      modalBarrierColor: Colors.black.withValues(
        alpha: brightness == Brightness.dark ? .52 : .32,
      ),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: p.surface,
      surfaceTintColor: Colors.transparent,
      shape: shape,
    ),
    dividerTheme: DividerThemeData(color: p.outlineSubtle),
    chipTheme: ChipThemeData(
      backgroundColor: p.surfaceSubtle,
      selectedColor: p.sage,
      side: BorderSide(color: p.outlineInteractive),
      labelStyle: TextStyle(color: p.text),
    ),
    listTileTheme: const ListTileThemeData(
      minTileHeight: 56,
      contentPadding: EdgeInsetsDirectional.symmetric(
        horizontal: 16,
        vertical: 4,
      ),
    ),
  );
}
