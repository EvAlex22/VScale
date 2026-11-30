import 'dart:convert';
import 'dart:ui' show PlatformDispatcher;
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

class I18nService {
  static final language = ValueNotifier('pt');
  static Map<String, Map<String, String>> _translations = {};

  static const languages = {
    'ru': {'flag': '🇷🇺', 'name': 'Русский'},
    'he': {'flag': '🇮🇱', 'name': 'עברית'},
    'pt': {'flag': '\u{1F1E7}\u{1F1F7}', 'name': 'Portugu\u00EAs'},
    'en': {'flag': '\u{1F1FA}\u{1F1F8}', 'name': 'English'},
    'es': {'flag': '\u{1F1EA}\u{1F1F8}', 'name': 'Espa\u00F1ol'},
    'fr': {'flag': '\u{1F1EB}\u{1F1F7}', 'name': 'Fran\u00E7ais'},
  };

  static Future<void> init() async {
    final systemLanguage = PlatformDispatcher.instance.locale.languageCode;
    if (languages.containsKey(systemLanguage)) setLanguage(systemLanguage);
    for (final lang in languages.keys) {
      final jsonStr = await rootBundle.loadString('assets/i18n/$lang.json');
      final Map<String, dynamic> data = json.decode(jsonStr);
      _translations[lang] = data.map((k, v) => MapEntry(k, v.toString()));
    }
  }

  static String get currentLanguage => language.value;

  static void setLanguage(String lang) {
    if (languages.containsKey(lang)) {
      language.value = lang;
    }
  }

  static const _appearance = {"en":{"appearance.title":"Appearance","appearance.system":"System","appearance.light":"Light","appearance.dark":"Dark","appearance.google":"Google account","appearance.signin":"Sign in with Google","appearance.signout":"Sign out","appearance.error":"Google sign-in failed. Please try again."},"he":{"appearance.title":"תצוגה","appearance.system":"מערכת","appearance.light":"בהיר","appearance.dark":"כהה","appearance.google":"חשבון Google","appearance.signin":"כניסה עם Google","appearance.signout":"התנתקות","appearance.error":"הכניסה ל-Google נכשלה. נסו שוב."},"ru":{"appearance.title":"Оформление","appearance.system":"Системная","appearance.light":"Светлая","appearance.dark":"Тёмная","appearance.google":"Аккаунт Google","appearance.signin":"Войти через Google","appearance.signout":"Выйти","appearance.error":"Не удалось войти через Google. Повторите попытку."},"pt":{"appearance.title":"Aparência","appearance.system":"Sistema","appearance.light":"Claro","appearance.dark":"Escuro","appearance.google":"Conta Google","appearance.signin":"Entrar com Google","appearance.signout":"Sair","appearance.error":"Falha ao entrar com Google. Tente novamente."},"es":{"appearance.title":"Apariencia","appearance.system":"Sistema","appearance.light":"Claro","appearance.dark":"Oscuro","appearance.google":"Cuenta de Google","appearance.signin":"Iniciar sesión con Google","appearance.signout":"Cerrar sesión","appearance.error":"Error al iniciar sesión. Inténtalo de nuevo."},"fr":{"appearance.title":"Apparence","appearance.system":"Système","appearance.light":"Clair","appearance.dark":"Sombre","appearance.google":"Compte Google","appearance.signin":"Se connecter avec Google","appearance.signout":"Se déconnecter","appearance.error":"Échec de la connexion Google. Réessayez."}};

  static const _ble = {"en":{"ble.adapter_off":"Enable Bluetooth and allow VScale access","ble.timeout":"Scale not found. Step on the scale and try again.","ble.scan_failed":"Unable to start Bluetooth scan. Try again."},"ru":{"ble.adapter_off":"Включите Bluetooth и разрешите доступ VScale","ble.timeout":"Весы не найдены. Встаньте на весы и повторите.","ble.scan_failed":"Не удалось начать поиск Bluetooth. Повторите."},"he":{"ble.adapter_off":"הפעילו Bluetooth ואפשרו גישה ל-VScale","ble.timeout":"המשקל לא נמצא. עלו עליו ונסו שוב.","ble.scan_failed":"לא ניתן להתחיל סריקת Bluetooth. נסו שוב."},"pt":{"ble.adapter_off":"Ative o Bluetooth e permita o acesso do VScale","ble.timeout":"Balança não encontrada. Suba e tente novamente.","ble.scan_failed":"Não foi possível iniciar a busca Bluetooth."},"es":{"ble.adapter_off":"Activa Bluetooth y permite acceso a VScale","ble.timeout":"Báscula no encontrada. Súbete e inténtalo otra vez.","ble.scan_failed":"No se pudo iniciar la búsqueda Bluetooth."},"fr":{"ble.adapter_off":"Activez Bluetooth et autorisez VScale","ble.timeout":"Balance introuvable. Montez dessus et réessayez.","ble.scan_failed":"Impossible de lancer la recherche Bluetooth."}};
  static String t(String key) {
    final ble = _ble[language.value]?[key];
    if (ble != null) return ble;
    final appearance = _appearance[language.value]?[key];
    if (appearance != null) return appearance;
    return _translations[language.value]?[key]
        ?? _translations['pt']?[key]
        ?? key;
  }
}
