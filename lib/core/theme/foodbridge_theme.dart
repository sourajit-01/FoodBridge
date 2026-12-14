import 'package:material_ui/material_ui.dart';

const plum = Color(0xff603675);
const ink = Color(0xff271b30);
const lilac = Color(0xffdcc2f4);
const lemon = Color(0xffffe38c);

ThemeData foodbridgeTheme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final scheme = ColorScheme.fromSeed(seedColor: plum, brightness: brightness)
      .copyWith(
        primary: dark ? lilac : plum,
        onPrimary: dark ? ink : Colors.white,
        secondary: dark ? const Color(0xffefd3ff) : const Color(0xff704878),
        tertiary: dark ? lemon : const Color(0xff725800),
        onTertiary: dark ? const Color(0xff382900) : Colors.white,
        tertiaryContainer: dark
            ? const Color(0xff4a3853)
            : const Color(0xffffefbc),
        onTertiaryContainer: dark ? lemon : const Color(0xff3d2b00),
        surface: dark ? const Color(0xff191220) : const Color(0xfff8f3fb),
        onSurface: dark ? const Color(0xfffaf1ff) : ink,
        onSurfaceVariant: dark
            ? const Color(0xffd0bedb)
            : const Color(0xff62566b),
        surfaceContainer: dark ? const Color(0xff271c31) : Colors.white,
        surfaceContainerHighest: dark
            ? const Color(0xff392b44)
            : const Color(0xffefe5f5),
        outlineVariant: dark
            ? const Color(0xff52435d)
            : const Color(0xffe4d7ea),
      );
  final base = ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: scheme,
    fontFamily: 'Inter',
    fontFamilyFallback: const ['InterCurrency', 'sans-serif'],
  );
  return base.copyWith(
    scaffoldBackgroundColor: scheme.surface,
    textTheme: base.textTheme.copyWith(
      headlineLarge: base.textTheme.headlineLarge?.copyWith(
        fontFamily: 'Manrope',
        fontWeight: FontWeight.w800,
        letterSpacing: -1.6,
        height: 1.12,
      ),
      headlineMedium: base.textTheme.headlineMedium?.copyWith(
        fontFamily: 'Manrope',
        fontWeight: FontWeight.w800,
        letterSpacing: -1.0,
      ),
      titleLarge: base.textTheme.titleLarge?.copyWith(
        fontFamily: 'Manrope',
        fontWeight: FontWeight.w700,
        letterSpacing: -.55,
      ),
      titleMedium: base.textTheme.titleMedium?.copyWith(
        fontFamily: 'Manrope',
        fontWeight: FontWeight.w700,
        letterSpacing: -.25,
      ),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: scheme.surface,
      foregroundColor: scheme.onSurface,
      centerTitle: false,
      elevation: 0,
      scrolledUnderElevation: 0,
      surfaceTintColor: Colors.transparent,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: scheme.surfaceContainer,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(15),
        borderSide: BorderSide(color: scheme.outlineVariant),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(15),
        borderSide: BorderSide(color: scheme.outlineVariant),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(0, 50),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
        textStyle: const TextStyle(fontWeight: FontWeight.w700),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 48),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
        side: BorderSide(color: scheme.outlineVariant),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      elevation: 0,
      indicatorColor: scheme.primary.withValues(alpha: .15),
      labelTextStyle: WidgetStateProperty.resolveWith(
        (state) => TextStyle(
          color: state.contains(WidgetState.selected)
              ? scheme.primary
              : scheme.onSurfaceVariant,
          fontFamily: 'Inter',
          fontSize: 10,
          fontWeight: FontWeight.w700,
        ),
      ),
      iconTheme: WidgetStateProperty.resolveWith(
        (state) => IconThemeData(
          color: state.contains(WidgetState.selected)
              ? scheme.primary
              : scheme.onSurfaceVariant,
          size: 23,
        ),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
  );
}
