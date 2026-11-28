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

  static const _shortcuts = {"en":{"health.shortcut":"Export latest weight via Shortcuts","health.shortcut_hint":"For AltStore: create the shortcut VScale Health. Direct HealthKit is not required.","health.shortcut_empty":"No saved weigh-ins.","health.shortcut_already":"This measurement was already exported directly.","health.shortcut_confirm":"Confirm this is your own weight and has not already been recorded in Health. Only weight and date will be sent.","health.shortcut_open":"Open Shortcuts","health.shortcut_check":"Shortcuts opened. Verify the entry in Apple Health; VScale cannot confirm it.","health.shortcut_error":"Could not open the shortcut. Check setup and try again."},"ru":{"health.shortcut":"Экспорт веса через Команды","health.shortcut_hint":"Для AltStore: создайте команду VScale Health. Прямой доступ к HealthKit не требуется.","health.shortcut_empty":"Нет сохранённых взвешиваний.","health.shortcut_already":"Это измерение уже экспортировано напрямую.","health.shortcut_confirm":"Убедитесь, что это ваш вес и он ещё не записан в Здоровье. Передаются только вес и дата.","health.shortcut_open":"Открыть Команды","health.shortcut_check":"Команды открыты. Проверьте запись в Здоровье: VScale не может подтвердить её.","health.shortcut_error":"Не удалось открыть команду. Проверьте настройку и повторите."},"he":{"health.shortcut":"ייצוא משקל אחרון דרך קיצורים","health.shortcut_hint":"עבור AltStore: צרו קיצור בשם VScale Health. אין צורך בגישה ישירה ל-HealthKit.","health.shortcut_empty":"אין שקילות שמורות.","health.shortcut_already":"מדידה זו כבר יוצאה ישירות.","health.shortcut_confirm":"ודאו שזה המשקל שלכם ושלא נרשם כבר בבריאות. רק המשקל והתאריך יועברו.","health.shortcut_open":"פתיחת קיצורים","health.shortcut_check":"קיצורים נפתחו. בדקו את הרשומה בבריאות; VScale לא יכול לאשר אותה.","health.shortcut_error":"לא ניתן לפתוח את הקיצור. בדקו את ההגדרות ונסו שוב."},"pt":{"health.shortcut":"Exportar último peso via Atalhos","health.shortcut_hint":"Para AltStore: crie o atalho VScale Health. O acesso direto ao HealthKit não é necessário.","health.shortcut_empty":"Nenhuma pesagem salva.","health.shortcut_already":"Esta medição já foi exportada diretamente.","health.shortcut_confirm":"Confirme que este peso é seu e ainda não foi registrado no app Saúde. Somente peso e data serão enviados.","health.shortcut_open":"Abrir Atalhos","health.shortcut_check":"Atalhos aberto. Verifique o registro no app Saúde; o VScale não pode confirmá-lo.","health.shortcut_error":"Não foi possível abrir o atalho. Verifique a configuração."},"es":{"health.shortcut":"Exportar último peso con Atajos","health.shortcut_hint":"Para AltStore: crea el atajo VScale Health. No se necesita acceso directo a HealthKit.","health.shortcut_empty":"No hay pesajes guardados.","health.shortcut_already":"Esta medición ya se exportó directamente.","health.shortcut_confirm":"Confirma que es tu peso y que aún no está registrado en Salud. Solo se enviarán peso y fecha.","health.shortcut_open":"Abrir Atajos","health.shortcut_check":"Atajos abierto. Comprueba el registro en Salud; VScale no puede confirmarlo.","health.shortcut_error":"No se pudo abrir el atajo. Comprueba la configuración."},"fr":{"health.shortcut":"Exporter le dernier poids via Raccourcis","health.shortcut_hint":"Pour AltStore : créez le raccourci VScale Health. Aucun accès direct à HealthKit n’est nécessaire.","health.shortcut_empty":"Aucune pesée enregistrée.","health.shortcut_already":"Cette mesure a déjà été exportée directement.","health.shortcut_confirm":"Confirmez qu’il s’agit de votre poids et qu’il n’est pas déjà enregistré dans Santé. Seuls le poids et la date seront transmis.","health.shortcut_open":"Ouvrir Raccourcis","health.shortcut_check":"Raccourcis ouvert. Vérifiez l’entrée dans Santé ; VScale ne peut pas la confirmer.","health.shortcut_error":"Impossible d’ouvrir le raccourci. Vérifiez la configuration."}};

  static String t(String key) {
    final shortcut = _shortcuts[language.value]?[key];
    if (shortcut != null) return shortcut;
    final appearance = _appearance[language.value]?[key];
    if (appearance != null) return appearance;
    return _translations[language.value]?[key]
        ?? _translations['pt']?[key]
        ?? key;
  }
}
