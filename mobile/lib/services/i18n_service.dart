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
  static const _cloud = {"en":{"cloud.title":"Cloud sync · D1","cloud.consent":"Upload all family profiles, measurements and goals to Cloudflare under your Google account? Other family members must agree. Local data remains available offline.","cloud.enable":"Enable cloud sync","cloud.now":"Sync now","cloud.disabled":"Local only","cloud.syncing":"Synchronizing…","cloud.synced":"Synchronized","cloud.signin":"Sign in with Google first","cloud.account":"Local data is bound to another Google account","cloud.config":"Cloud setup required: Google server client ID","cloud.conflict":"Conflicting edits: local data preserved","cloud.retry":"Remote data changed; retrying on next sync","cloud.offline":"Cloud unavailable; local data preserved","cloud.size":"History exceeds sync limit; local data preserved"},"ru":{"cloud.title":"Облачная синхронизация · D1","cloud.consent":"Передавать все семейные профили, измерения и цели в Cloudflare под вашим аккаунтом Google? Необходимо согласие членов семьи. Локальные данные останутся доступны без интернета.","cloud.enable":"Включить синхронизацию","cloud.now":"Синхронизировать сейчас","cloud.disabled":"Только локальное хранение","cloud.syncing":"Синхронизация…","cloud.synced":"Синхронизировано","cloud.signin":"Сначала войдите через Google","cloud.account":"Локальная база привязана к другому аккаунту Google","cloud.config":"Необходима настройка Google Server Client ID","cloud.conflict":"Конфликт изменений: локальные данные сохранены","cloud.retry":"Облачные данные изменились, повторим при следующей синхронизации","cloud.offline":"Облако недоступно, локальные данные сохранены","cloud.size":"История превышает лимит, локальные данные сохранены"},"he":{"cloud.title":"סנכרון ענן · D1","cloud.consent":"להעלות את כל הפרופילים, המדידות והיעדים המשפחתיים ל-Cloudflare בחשבון Google שלך? נדרשת הסכמת בני המשפחה. הנתונים המקומיים יישארו זמינים ללא אינטרנט.","cloud.enable":"הפעלת סנכרון","cloud.now":"סנכרון כעת","cloud.disabled":"אחסון מקומי בלבד","cloud.syncing":"מסנכרן…","cloud.synced":"סונכרן","cloud.signin":"יש להתחבר תחילה ל-Google","cloud.account":"הנתונים המקומיים משויכים לחשבון Google אחר","cloud.config":"נדרשת הגדרת Google Server Client ID","cloud.conflict":"התנגשות שינויים: הנתונים המקומיים נשמרו","cloud.retry":"נתוני הענן השתנו; ניסיון נוסף בסנכרון הבא","cloud.offline":"הענן אינו זמין; הנתונים המקומיים נשמרו","cloud.size":"ההיסטוריה חורגת מהמגבלה; הנתונים המקומיים נשמרו"},"pt":{"cloud.title":"Sincronização em nuvem · D1","cloud.consent":"Enviar todos os perfis, medições e metas da família ao Cloudflare na sua conta Google? É necessário consentimento dos familiares. Os dados locais continuam disponíveis offline.","cloud.enable":"Ativar sincronização","cloud.now":"Sincronizar agora","cloud.disabled":"Somente local","cloud.syncing":"Sincronizando…","cloud.synced":"Sincronizado","cloud.signin":"Entre com Google","cloud.account":"Dados locais vinculados a outra conta Google","cloud.config":"Configure o Google Server Client ID","cloud.conflict":"Conflito de alterações: dados locais preservados","cloud.retry":"Dados remotos alterados; nova tentativa na próxima sincronização","cloud.offline":"Nuvem indisponível; dados locais preservados","cloud.size":"Histórico acima do limite; dados locais preservados"},"es":{"cloud.title":"Sincronización en la nube · D1","cloud.consent":"¿Subir los perfiles, mediciones y metas familiares a Cloudflare con tu cuenta Google? Se requiere el consentimiento familiar. Los datos locales siguen disponibles sin conexión.","cloud.enable":"Activar sincronización","cloud.now":"Sincronizar ahora","cloud.disabled":"Solo local","cloud.syncing":"Sincronizando…","cloud.synced":"Sincronizado","cloud.signin":"Inicia sesión con Google","cloud.account":"Datos locales vinculados a otra cuenta Google","cloud.config":"Configura Google Server Client ID","cloud.conflict":"Conflicto de cambios: datos locales conservados","cloud.retry":"Datos remotos modificados; se reintentará","cloud.offline":"Nube no disponible; datos locales conservados","cloud.size":"Historial supera el límite; datos locales conservados"},"fr":{"cloud.title":"Synchronisation cloud · D1","cloud.consent":"Envoyer les profils, mesures et objectifs familiaux à Cloudflare via votre compte Google ? Le consentement des proches est nécessaire. Les données locales restent disponibles hors ligne.","cloud.enable":"Activer la synchronisation","cloud.now":"Synchroniser maintenant","cloud.disabled":"Local uniquement","cloud.syncing":"Synchronisation…","cloud.synced":"Synchronisé","cloud.signin":"Connectez-vous à Google","cloud.account":"Données locales liées à un autre compte Google","cloud.config":"Configurez Google Server Client ID","cloud.conflict":"Conflit de modifications : données locales conservées","cloud.retry":"Données distantes modifiées ; nouvel essai ultérieur","cloud.offline":"Cloud indisponible ; données locales conservées","cloud.size":"Historique trop volumineux ; données locales conservées"}};
  static String t(String key) {
    final cloud = _cloud[language.value]?[key];
    if (cloud != null) return cloud;
    final ble = _ble[language.value]?[key];
    if (ble != null) return ble;
    final appearance = _appearance[language.value]?[key];
    if (appearance != null) return appearance;
    return _translations[language.value]?[key]
        ?? _translations['pt']?[key]
        ?? key;
  }
}
