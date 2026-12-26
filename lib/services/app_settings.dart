import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../l10n/app_strings.dart';

class AppThemePreset {
  const AppThemePreset({
    required this.id,
    required this.nameKey,
    required this.seedColor,
    required this.darkScaffoldBg,
    required this.darkSurfaceBg,
    required this.lightScaffoldBg,
    required this.lightSurfaceBg,
  });

  final String id;
  final String nameKey;
  final Color seedColor;
  final Color darkScaffoldBg;
  final Color darkSurfaceBg;
  final Color lightScaffoldBg;
  final Color lightSurfaceBg;
}

class AppSettingsController extends ChangeNotifier {
  static const _langKey = 'satalign_lang_code';
  static const _themeModeKey = 'satalign_theme_mode';
  static const _accentKey = 'satalign_accent_theme';
  static const _offsetKey = 'satalign_default_offset';
  static const _beepKey = 'satalign_beep_enabled';
  static const _soundStyleKey = 'satalign_sound_style';
  static const _hapticKey = 'satalign_haptic_enabled';

  static const List<AppThemePreset> themePresets = [
    AppThemePreset(
      id: 'cyan',
      nameKey: 'theme_cyan',
      seedColor: Color(0xFF00D2FF),
      darkScaffoldBg: Color(0xFF0A101E),
      darkSurfaceBg: Color(0xFF0F172A),
      lightScaffoldBg: Color(0xFFF3F7FC),
      lightSurfaceBg: Color(0xFFFFFFFF),
    ),
    AppThemePreset(
      id: 'emerald',
      nameKey: 'theme_emerald',
      seedColor: Color(0xFF00E676),
      darkScaffoldBg: Color(0xFF071612),
      darkSurfaceBg: Color(0xFF0D211B),
      lightScaffoldBg: Color(0xFFF2FBF6),
      lightSurfaceBg: Color(0xFFFFFFFF),
    ),
    AppThemePreset(
      id: 'gold',
      nameKey: 'theme_gold',
      seedColor: Color(0xFFFFB300),
      darkScaffoldBg: Color(0xFF141008),
      darkSurfaceBg: Color(0xFF1F190D),
      lightScaffoldBg: Color(0xFFFFFBF0),
      lightSurfaceBg: Color(0xFFFFFFFF),
    ),
    AppThemePreset(
      id: 'crimson',
      nameKey: 'theme_crimson',
      seedColor: Color(0xFFFF5252),
      darkScaffoldBg: Color(0xFF160B0E),
      darkSurfaceBg: Color(0xFF221116),
      lightScaffoldBg: Color(0xFFFFF5F5),
      lightSurfaceBg: Color(0xFFFFFFFF),
    ),
    AppThemePreset(
      id: 'violet',
      nameKey: 'theme_violet',
      seedColor: Color(0xFFB388FF),
      darkScaffoldBg: Color(0xFF100B1D),
      darkSurfaceBg: Color(0xFF1A122E),
      lightScaffoldBg: Color(0xFFF7F4FF),
      lightSurfaceBg: Color(0xFFFFFFFF),
    ),
  ];

  // 'system' means follow device locale automatically
  String _languagePref = 'system';
  ThemeMode _themeMode = ThemeMode.dark;
  String _accentThemeId = 'cyan';
  double _defaultDishOffsetDeg = 22.0;
  bool _beepEnabled = true;
  String _soundStyle = 'satfinder'; // 'satfinder' | 'classic'
  bool _hapticEnabled = true;

  String get languagePref => _languagePref;
  ThemeMode get themeMode => _themeMode;
  String get accentThemeId => _accentThemeId;
  double get defaultDishOffsetDeg => _defaultDishOffsetDeg;
  bool get beepEnabled => _beepEnabled;
  String get soundStyle => _soundStyle;
  bool get hapticEnabled => _hapticEnabled;

  AppThemePreset get currentThemePreset => themePresets.firstWhere(
        (t) => t.id == _accentThemeId,
        orElse: () => themePresets.first,
      );

  /// Effective language code: resolves 'system' to the device's OS locale,
  /// falling back to 'en' if the device locale is not one of the 9 supported languages.
  String get effectiveLanguageCode {
    if (_languagePref != 'system' &&
        AppStrings.supportedCodes.contains(_languagePref)) {
      return _languagePref;
    }
    final deviceLang =
        PlatformDispatcher.instance.locale.languageCode.toLowerCase();
    if (AppStrings.supportedCodes.contains(deviceLang)) {
      return deviceLang;
    }
    return 'en';
  }

  bool get isRtl => effectiveLanguageCode == 'ar';

  /// Aktif dile göre otomatik bölgesel para birimi simgesi:
  /// Türkçe -> ₺ | Avrupa dilleri -> € | Rusça -> ₽ | İngilizce & Arapça -> $
  String get currencySymbol {
    switch (effectiveLanguageCode) {
      case 'tr':
        return '₺';
      case 'de':
      case 'fr':
      case 'it':
      case 'es':
      case 'pt':
        return '€';
      case 'ru':
        return '₽';
      default:
        return r'$';
    }
  }

  String t(String key) => AppStrings.translate(effectiveLanguageCode, key);

  ThemeData buildDarkTheme() {
    final preset = currentThemePreset;
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      scaffoldBackgroundColor: preset.darkScaffoldBg,
      colorScheme: ColorScheme.fromSeed(
        seedColor: preset.seedColor,
        brightness: Brightness.dark,
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: preset.darkSurfaceBg,
        foregroundColor: Colors.white,
        elevation: 0,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: preset.darkSurfaceBg,
        indicatorColor: preset.seedColor.withOpacity(0.22),
      ),
    );
  }

  ThemeData buildLightTheme() {
    final preset = currentThemePreset;
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      scaffoldBackgroundColor: preset.lightScaffoldBg,
      colorScheme: ColorScheme.fromSeed(
        seedColor: preset.seedColor,
        brightness: Brightness.light,
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: preset.lightSurfaceBg,
        foregroundColor: const Color(0xFF0F172A),
        elevation: 0.5,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: preset.lightSurfaceBg,
        indicatorColor: preset.seedColor.withOpacity(0.22),
      ),
    );
  }

  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _languagePref = prefs.getString(_langKey) ?? 'system';
      final tm = prefs.getString(_themeModeKey) ?? 'dark';
      _themeMode = tm == 'light'
          ? ThemeMode.light
          : tm == 'system'
              ? ThemeMode.system
              : ThemeMode.dark;
      _accentThemeId = prefs.getString(_accentKey) ?? 'cyan';
      _defaultDishOffsetDeg = prefs.getDouble(_offsetKey) ?? 22.0;
      _beepEnabled = prefs.getBool(_beepKey) ?? true;
      _soundStyle = prefs.getString(_soundStyleKey) ?? 'satfinder';
      _hapticEnabled = prefs.getBool(_hapticKey) ?? true;
      notifyListeners();
    } catch (_) {}
  }

  Future<void> setLanguagePref(String code) async {
    _languagePref = code;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_langKey, code);
    } catch (_) {}
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    _themeMode = mode;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      final val = mode == ThemeMode.light
          ? 'light'
          : mode == ThemeMode.system
              ? 'system'
              : 'dark';
      await prefs.setString(_themeModeKey, val);
    } catch (_) {}
  }

  Future<void> setAccentTheme(String id) async {
    _accentThemeId = id;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_accentKey, id);
    } catch (_) {}
  }

  Future<void> setDefaultDishOffset(double deg) async {
    _defaultDishOffsetDeg = deg;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setDouble(_offsetKey, deg);
    } catch (_) {}
  }

  Future<void> setBeepEnabled(bool v) async {
    _beepEnabled = v;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_beepKey, v);
    } catch (_) {}
  }

  Future<void> setSoundStyle(String style) async {
    _soundStyle = style;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_soundStyleKey, style);
    } catch (_) {}
  }

  Future<void> setHapticEnabled(bool v) async {
    _hapticEnabled = v;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_hapticKey, v);
    } catch (_) {}
  }
}

final AppSettingsController appSettings = AppSettingsController();
