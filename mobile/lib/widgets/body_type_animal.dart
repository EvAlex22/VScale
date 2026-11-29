import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import '../services/i18n_service.dart';

enum BodyAnimal {
  lion, bison, elephant, panther, wolf, bear, cheetah, lynx, otter, deer, hare
}

/// Uses the original 4x3 classification coordinates without changing the
/// calculation. The last cell deliberately has no assigned animal.
class BodyTypeAnimal extends StatelessWidget {
  const BodyTypeAnimal({
    super.key, required this.row, required this.col,
    required this.bodyTypeKey, required this.bmi, required this.fatPercent,
    this.age,
  });
  final int row, col;
  final String bodyTypeKey;
  final double bmi, fatPercent;
  final int? age;

  static BodyAnimal? animalFor(int row, int col, {int? age}) {
    if (age != null && age < 18) return null;
    if (row < 0 || row > 3 || col < 0 || col > 2) return null;
    final index = row * 3 + col;
    return index < BodyAnimal.values.length ? BodyAnimal.values[index] : null;
  }

  static const _names = {
    'en': ['Lion','Bison','Elephant','Panther','Wolf','Bear','Cheetah','Lynx','Otter','Deer','Hare'],
    'ru': ['Лев','Бизон','Слон','Пантера','Волк','Медведь','Гепард','Рысь','Выдра','Олень','Заяц'],
    'he': ['אריה','ביזון','פיל','פנתר','זאב','דוב','ברדלס','שונר','לוטרה','אייל','ארנבת'],
    'pt': ['Leão','Bisão','Elefante','Pantera','Lobo','Urso','Guepardo','Lince','Lontra','Cervo','Lebre'],
    'es': ['León','Bisonte','Elefante','Pantera','Lobo','Oso','Guepardo','Lince','Nutria','Ciervo','Liebre'],
    'fr': ['Lion','Bison','Éléphant','Panthère','Loup','Ours','Guépard','Lynx','Loutre','Cerf','Lièvre'],
  };
  static const _copy = {
    'en': ['Body-build symbol, not a medical assessment.', 'No animal assigned to this combination.', 'Adult body-type categories are not applied to children.', 'All symbols'],
    'ru': ['Символ комплекции, не медицинская оценка.', 'Для этого сочетания символ не назначен.', 'Взрослая классификация телосложения не применяется к детям.', 'Все символы'],
    'he': ['סמל למבנה הגוף, לא הערכה רפואית.', 'לא הוגדר סמל לשילוב זה.', 'סיווג מבנה הגוף למבוגרים אינו מיושם על ילדים.', 'כל הסמלים'],
    'pt': ['Símbolo corporal, não uma avaliação médica.', 'Nenhum símbolo para esta combinação.', 'As categorias de adultos não se aplicam a crianças.', 'Todos os símbolos'],
    'es': ['Símbolo corporal, no una evaluación médica.', 'No hay símbolo para esta combinación.', 'Las categorías de adultos no se aplican a niños.', 'Todos los símbolos'],
    'fr': ['Symbole corporel, pas une évaluation médicale.', 'Aucun symbole pour cette combinaison.', 'Les catégories adultes ne concernent pas les enfants.', 'Tous les symboles'],
  };
  static String animalName(BodyAnimal animal, String language) =>
      (_names[language] ?? _names['en']!)[animal.index];

  @override
  Widget build(BuildContext context) {
    final language = I18nService.currentLanguage;
    final copy = _copy[language] ?? _copy['en']!;
    final animal = animalFor(row, col, age: age);
    final child = age != null && age! < 18;
    return Column(
      key: const ValueKey('body-type-animal-card'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (animal != null) ...[
          Text(I18nService.t('body_type.$bodyTypeKey'),
            style: TextStyle(fontSize: 19, fontWeight: FontWeight.w700, color: AppColors.blue),
            textAlign: TextAlign.center),
          const SizedBox(height: 12),
          Center(child: AnimalIllustration(animal: animal, width: 216)),
          const SizedBox(height: 8),
          Text(animalName(animal, language),
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: AppColors.textPrimary),
            textAlign: TextAlign.center),
          const SizedBox(height: 12),
        ] else
          Text(child ? copy[2] : copy[1],
            style: TextStyle(fontSize: 13, color: AppColors.textSecondary),
            textAlign: TextAlign.center),
        const SizedBox(height: 10),
        Row(children: [
          Expanded(child: _metric('BMI', bmi.toStringAsFixed(1))),
          const SizedBox(width: 10),
          Expanded(child: _metric(I18nService.t('report.fat'), '${fatPercent.toStringAsFixed(1)}%')),
        ]),
        const SizedBox(height: 10),
        Text(copy[0], textAlign: TextAlign.center,
          style: TextStyle(fontSize: 11, color: AppColors.textMuted)),
        if (animal != null) ...[
          const SizedBox(height: 8),
          Theme(
            data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
            child: ExpansionTile(
              tilePadding: EdgeInsets.zero,
              title: Text(copy[3], style: TextStyle(fontSize: 13, color: AppColors.textSecondary)),
              children: [
                Wrap(spacing: 6, runSpacing: 8, alignment: WrapAlignment.center,
                  children: [
                    for (final item in BodyAnimal.values)
                      SizedBox(width: 64, child: Column(children: [
                        Container(
                          decoration: BoxDecoration(border: Border.all(
                            color: item == animal ? AppColors.blue : AppColors.borderLight,
                            width: item == animal ? 2 : 1), borderRadius: BorderRadius.circular(10)),
                          padding: const EdgeInsets.all(2),
                          child: AnimalIllustration(animal: item, width: 56),
                        ),
                        const SizedBox(height: 3),
                        Text(animalName(item, language), textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 10, color: AppColors.textSecondary)),
                      ])),
                  ]),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _metric(String title, String value) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(color: AppColors.blueLight, borderRadius: BorderRadius.circular(12)),
    child: Column(children: [
      Text(title, style: TextStyle(fontSize: 12, color: AppColors.textSecondary)),
      const SizedBox(height: 4),
      Text(value, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: AppColors.blue)),
    ]),
  );
}

/// Original low-poly illustrations, cropped from the approved artwork.
/// The sheet is 288×240, arranged in four rows of three 96×60 cells.
class AnimalIllustration extends StatelessWidget {
  const AnimalIllustration({super.key, required this.animal, required this.width});
  final BodyAnimal animal;
  final double width;
  static const assetPath = 'assets/images/body_animals.webp';

  @override
  Widget build(BuildContext context) {
    final height = width * 60 / 96;
    final col = animal.index % 3;
    final row = animal.index ~/ 3;
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: SizedBox(
        key: ValueKey('animal-${animal.name}'),
        width: width, height: height,
        child: Stack(clipBehavior: Clip.hardEdge, children: [
          Positioned(
            left: -col * width, top: -row * height,
            width: width * 3, height: height * 4,
            child: Image.asset(assetPath, fit: BoxFit.fill, filterQuality: FilterQuality.medium,
              excludeFromSemantics: true),
          ),
        ]),
      ),
    );
  }
}
