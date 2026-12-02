import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:bioscale_mobile/widgets/body_type_animal.dart';
import 'package:bioscale_mobile/services/i18n_service.dart';
import 'package:bioscale_mobile/theme/app_theme.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('eleven animals preserve all adult cell mappings', () {
    for (var i = 0; i < 11; i++) {
      expect(BodyTypeAnimal.animalFor(i ~/ 3, i % 3, age: 30), BodyAnimal.values[i]);
    }
    expect(BodyTypeAnimal.animalFor(3, 2, age: 30), isNull);
    expect(BodyTypeAnimal.animalFor(0, 0, age: 12), isNull);
    expect(BodyTypeAnimal.animalFor(0, 0, age: 18), BodyAnimal.lion);
  });

  test('all 33 shapes have three distinct deformation strengths', () {
    for (final animal in BodyAnimal.values) {
      expect(AnimalVariant.values.map((v) => AnimalVariantPainter.amplitude(animal, v)).toSet().length, 3);
    }
  });

  test('adult depth chooses three distinct visual variants', () {
    AnimalVariant elephant(double bmi, double fat) => BodyTypeAnimal.variantFor(
      row: 0, col: 2, bmi: bmi, fatPercent: fat, fatLow: 12, fatHigh: 18);
    expect(elephant(25, 19), AnimalVariant.base);
    expect(elephant(32, 39), AnimalVariant.moderate);
    expect(elephant(40, 60), AnimalVariant.pronounced);
    expect(elephant(100, 100), AnimalVariant.pronounced);
    expect(elephant(double.nan, 30), AnimalVariant.base);
    AnimalVariant deer(double bmi, double fat) => BodyTypeAnimal.variantFor(
      row: 3, col: 0, bmi: bmi, fatPercent: fat, fatLow: 12, fatHigh: 18);
    expect(deer(18.4, 11.9), AnimalVariant.base);
    expect(deer(12, 0), AnimalVariant.pronounced);
  });

  test('white matte is removed but colored animal pixels are preserved', () {
    final pixels = Uint8List.fromList(List.generate(12*16*4, (i) => 255));
    final offset = (1*12+1)*4;
    pixels[offset] = 60;
    pixels[offset+1] = 100;
    pixels[offset+2] = 120;
    AnimalIllustration.removeWhiteMatte(pixels,12,16);
    expect(pixels[3],0);
    expect(pixels[offset+3],255);
    expect(pixels[offset],60);
  });
  test('approved atlas is bundled', () async {
    final bytes = await rootBundle.load(AnimalIllustration.assetPath);
    expect(bytes.lengthInBytes, 4650);
    expect(bytes.getUint8(0), 0x52);
  });

  testWidgets('full grid, selected accent, no labels, both themes, children neutral', (tester) async {
    await I18nService.init();
    I18nService.setLanguage('ru');
    Future<void> render(bool dark, int age) async {
      AppColors.dark = dark;
      await tester.pumpWidget(MaterialApp(
        theme: ThemeData(brightness: dark ? Brightness.dark : Brightness.light),
        home: Scaffold(body: Center(child: SizedBox(width: 300,
          child: BodyTypeAnimal(row: 0, col: 2, bodyTypeKey: 'obesity',
            bmi: 40, fatPercent: 60, fatLow: 12, fatHigh: 18, age: age),
        ))),
      ));
      await tester.pump();
    }

    for (final dark in [false, true]) {
      await render(dark, 40);
      expect(find.byType(AnimalIllustration), findsNWidgets(11));
      expect(find.text('Слон'), findsNothing);
      expect(find.byType(ExpansionTile), findsNothing);
      for (var r = 0; r < 4; r++) {
        for (var c = 0; c < 3; c++) {
          expect(find.byKey(ValueKey('body-type-cell-$r-$c')), findsOneWidget);
        }
      }
      final variants = tester.widgetList<AnimalIllustration>(find.byType(AnimalIllustration));
      expect(variants.where((w) => w.selected).single.animal, BodyAnimal.elephant);
      expect(variants.where((w) => w.selected).single.variant, AnimalVariant.pronounced);
      final selected = tester.widget<Container>(find.byKey(const ValueKey('body-type-cell-0-2')));
      final decoration = selected.decoration as BoxDecoration;
      expect(decoration.color, AppColors.blue);
      expect(decoration.border, isNull);
      final other = tester.widget<Container>(find.byKey(const ValueKey('body-type-cell-0-0')));
      expect((other.decoration as BoxDecoration).color, isNot(AppColors.bgMain));
      expect((other.decoration as BoxDecoration).border, isNull);
      expect(tester.takeException(), isNull);
    }

    await render(false, 12);
    expect(find.byType(AnimalIllustration), findsNWidgets(11));
    expect(tester.widgetList<AnimalIllustration>(find.byType(AnimalIllustration)).any((w) => w.selected), isFalse);
    expect(find.text('Взрослая классификация телосложения не применяется к детям.'), findsOneWidget);
    AppColors.dark = false;
  });
}
