import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

const String kShopRollLocalePrefKey = 'shoproll_locale_code';

class AppLocaleController extends ValueNotifier<Locale> {
  AppLocaleController() : super(const Locale('en'));

  bool get isHindi => value.languageCode == 'hi';

  Future<void> loadSavedLocale() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final String? code = prefs.getString(kShopRollLocalePrefKey);
      if (code == 'hi' || code == 'en') {
        value = Locale(code!);
      }
    } catch (_) {
      // Keep default Locale('en') if preferences are unavailable.
    }
  }

  Future<void> setLanguageCode(String code) async {
    final normalized = code == 'hi' ? 'hi' : 'en';
    value = Locale(normalized);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(kShopRollLocalePrefKey, normalized);
    } catch (_) {
      // Ignore persistence errors in restricted web contexts.
    }
  }

  Future<void> toggleLanguage() => setLanguageCode(isHindi ? 'en' : 'hi');

  String tr(String en, String hi) => isHindi ? hi : en;
}

final AppLocaleController appLocaleController = AppLocaleController();
