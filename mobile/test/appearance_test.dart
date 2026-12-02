import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:bioscale_mobile/theme/app_theme.dart';
import 'package:bioscale_mobile/services/i18n_service.dart';
import 'package:bioscale_mobile/calculations/body_composition.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('appearance follows system only in system mode', () {
    for (final brightness in Brightness.values) {
      expect(AppTheme.isDark(ThemeMode.dark, brightness), isTrue);
      expect(AppTheme.isDark(ThemeMode.light, brightness), isFalse);
      expect(AppTheme.isDark(ThemeMode.system, brightness), brightness == Brightness.dark);
    }
  });

  test('Russian metabolic age labels are short and equal age is normal', () async {
    await I18nService.init();
    I18nService.setLanguage('ru');
    final metrics = getAllMetrics(83, 175, 35, 'M', impedance: 500);
    for (final entry in {29: 'Моложе', 35: 'Норма', 37: 'Старше', 40: 'Намного старше'}.entries) {
      final classifications = getClassifications(
        {...metrics, 'metabolic_age': entry.key}, 'M', 35, 175);
      expect(classifications['metabolic_age']!.name, 'Метаболический возраст');
      expect(classifications['metabolic_age']!.label, entry.value);
      expect(classifications['metabolic_age']!.unit, 'лет');
    }
    expect(I18nService.t('overview.app_name'), 'VScale');
  });
}
