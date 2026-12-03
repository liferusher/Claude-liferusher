import 'package:material_ui/material_ui.dart';

/// Calm & soft palette (see .claude/skills/flutter-conventions).
abstract final class AppColors {
  static const softBlue = Color(0xFF9FD3F2);
  static const softPink = Color(0xFFF5B6C8);
  static const warmWhite = Color(0xFFFBF8F6);
  static const slate = Color(0xFF3A4250);

  static const deepBlue = Color(0xFF2F6F99); // text-safe blue on light bg
  static const deepPink = Color(0xFFB4436A); // text-safe pink on light bg

  static const nightBg = Color(0xFF1E2230);
  static const nightSurface = Color(0xFF282D3D);
  static const nightText = Color(0xFFE8EAF0);
}

ThemeData buildTheme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final scheme =
      ColorScheme.fromSeed(
        seedColor: AppColors.softBlue,
        brightness: brightness,
      ).copyWith(
        primary: dark ? AppColors.softBlue : AppColors.deepBlue,
        secondary: dark ? AppColors.softPink : AppColors.deepPink,
        surface: dark ? AppColors.nightSurface : Colors.white,
        onSurface: dark ? AppColors.nightText : AppColors.slate,
      );
  const radius = BorderRadius.all(Radius.circular(20));
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: dark ? AppColors.nightBg : AppColors.warmWhite,
    cardTheme: const CardThemeData(
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: radius),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(160, 56),
        shape: const RoundedRectangleBorder(borderRadius: radius),
        textStyle: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
      ),
    ),
    chipTheme: const ChipThemeData(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(16)),
      ),
    ),
  );
}

/// Shared animation timing: gentle, 250 ms ease-out.
const kGentle = Duration(milliseconds: 250);
