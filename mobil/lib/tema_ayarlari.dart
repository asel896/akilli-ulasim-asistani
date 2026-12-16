import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class TemaDeposu {
  const TemaDeposu();

  static const _anahtar = 'koyu_tema_aktif';

  Future<bool> koyuModuGetir() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_anahtar) ?? false;
  }

  Future<void> koyuModuKaydet(bool koyu) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_anahtar, koyu);
  }
}

class TemaRenkleri {
  const TemaRenkleri({
    required this.primary,
    required this.primarySoft,
    required this.bg,
    required this.surface,
    required this.surfaceAlt,
    required this.border,
    required this.inputBorder,
    required this.textMain,
    required this.textMuted,
  });

  final Color primary;
  final Color primarySoft;
  final Color bg;
  final Color surface;
  final Color surfaceAlt;
  final Color border;
  final Color inputBorder;
  final Color textMain;
  final Color textMuted;

  static const acik = TemaRenkleri(
    primary: Color(0xFF0F5C54),
    primarySoft: Color(0xFFE6F4F1),
    bg: Color(0xFFF3F6F8),
    surface: Colors.white,
    surfaceAlt: Color(0xFFF8FAFC),
    border: Color(0xFFE2E8F0),
    inputBorder: Color(0xFFCBD5E1),
    textMain: Color(0xFF0F172A),
    textMuted: Color(0xFF475569),
  );

  static const koyu = TemaRenkleri(
    primary: Color(0xFF2DD4BF),
    primarySoft: Color(0xFF134E4A),
    bg: Color(0xFF0B1120),
    surface: Color(0xFF111827),
    surfaceAlt: Color(0xFF1E293B),
    border: Color(0xFF334155),
    inputBorder: Color(0xFF475569),
    textMain: Color(0xFFF1F5F9),
    textMuted: Color(0xFF94A3B8),
  );

  static TemaRenkleri of(BuildContext context) {
    return Theme.of(context).brightness == Brightness.dark ? koyu : acik;
  }
}

ThemeData temaOlustur({required bool koyu}) {
  final r = koyu ? TemaRenkleri.koyu : TemaRenkleri.acik;
  final scheme = ColorScheme.fromSeed(
    seedColor: const Color(0xFF0F5C54),
    brightness: koyu ? Brightness.dark : Brightness.light,
    primary: r.primary,
    surface: r.surface,
  );

  return ThemeData(
    useMaterial3: true,
    brightness: koyu ? Brightness.dark : Brightness.light,
    colorScheme: scheme,
    scaffoldBackgroundColor: r.bg,
    appBarTheme: AppBarTheme(
      backgroundColor: r.surface,
      foregroundColor: r.textMain,
      elevation: 0,
      scrolledUnderElevation: 0,
      surfaceTintColor: Colors.transparent,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: r.surfaceAlt,
      contentPadding: const EdgeInsets.symmetric(
        horizontal: 14,
        vertical: 13,
      ),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: r.inputBorder),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: r.inputBorder),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: r.primary, width: 1.8),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: scheme.error),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: scheme.error, width: 1.8),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: r.primary,
        foregroundColor: koyu ? const Color(0xFF042F2E) : Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
        ),
        textStyle: const TextStyle(
          fontWeight: FontWeight.w600,
          fontSize: 15,
        ),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: r.textMain,
        backgroundColor: r.surfaceAlt,
        side: BorderSide(color: r.border),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
        textStyle: const TextStyle(
          fontWeight: FontWeight.w500,
          fontSize: 13,
        ),
      ),
    ),
  );
}