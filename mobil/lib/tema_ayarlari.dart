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
    primary: Color(0xFF153D67),
    primarySoft: Color(0xFFDDF3F4),
    bg: Color(0xFFF3F8FA),
    surface: Colors.white,
    surfaceAlt: Color(0xFFF6FAFC),
    border: Color(0xFFD2E2E8),
    inputBorder: Color(0xFFAFC6D1),
    textMain: Color(0xFF09192C),
    textMuted: Color(0xFF405B6B),
  );

  static const koyu = TemaRenkleri(
    primary: Color(0xFF2BC9C8),
    primarySoft: Color(0xFF153D67),
    bg: Color(0xFF09192C),
    surface: Color(0xFF102942),
    surfaceAlt: Color(0xFF153D55),
    border: Color(0xFF315770),
    inputBorder: Color(0xFF527789),
    textMain: Color(0xFFF2FAFC),
    textMuted: Color(0xFFB3E5E5),
  );

  static TemaRenkleri of(BuildContext context) {
    return Theme.of(context).brightness == Brightness.dark ? koyu : acik;
  }
}

ThemeData temaOlustur({required bool koyu}) {
  final r = koyu ? TemaRenkleri.koyu : TemaRenkleri.acik;
  final scheme = ColorScheme.fromSeed(
    seedColor: const Color(0xFF153D67),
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
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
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
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: r.textMain,
        backgroundColor: r.surfaceAlt,
        side: BorderSide(color: r.border),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        textStyle: const TextStyle(fontWeight: FontWeight.w500, fontSize: 13),
      ),
    ),
  );
}
