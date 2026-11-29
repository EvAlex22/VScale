import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:bioscale_mobile/widgets/body_type_animal.dart';
import 'package:bioscale_mobile/services/i18n_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('all eleven approved animal mappings and empty cell', () {
    for (var i = 0; i < 11; i++) {
      expect(BodyTypeAnimal.animalFor(i ~/ 3, i % 3, age: 30), BodyAnimal.values[i]);
    }
    expect(BodyTypeAnimal.animalFor(3, 2, age: 30), isNull);
    expect(BodyTypeAnimal.animalFor(0, 0, age: 12), isNull);
    expect(BodyTypeAnimal.animalFor(0, 0, age: 18), BodyAnimal.lion);
  });
  test('approved illustration atlas is bundled', () async {
    final bytes = await rootBundle.load(AnimalIllustration.assetPath);
    expect(bytes.lengthInBytes, 4650);
    expect(bytes.getUint8(0), 0x52);
  });
  testWidgets('adult report renders animal, not old grid', (tester) async {
    await I18nService.init();
    I18nService.setLanguage('ru');
    await tester.pumpWidget(const MaterialApp(home: Scaffold(
      body: BodyTypeAnimal(row: 1, col: 2, bodyTypeKey: 'slightly_overweight',
        bmi: 23, fatPercent: 25, age: 40),
    )));
    expect(find.byKey(const ValueKey('animal-bear')), findsOneWidget);
    expect(find.text('Медведь'), findsOneWidget);
    expect(find.text('Символ комплекции, не медицинская оценка.'), findsOneWidget);
  });
}
