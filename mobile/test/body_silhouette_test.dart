import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:bioscale_mobile/widgets/body_silhouette.dart';

void main() {
  test('silhouette uses profile sex and age, not weight', () {
    expect(BodySilhouette.kindFor('M', 47), BodySilhouetteKind.male);
    expect(BodySilhouette.kindFor('F', 45), BodySilhouetteKind.female);
    expect(BodySilhouette.kindFor('M', 10), BodySilhouetteKind.child);
    expect(BodySilhouette.kindFor('F', 17), BodySilhouetteKind.child);
    expect(BodySilhouette.kindFor('F', 18), BodySilhouetteKind.female);
    expect(BodySilhouette.kindFor('M', null), BodySilhouetteKind.male);
    expect(BodySilhouette.assetFor(BodySilhouetteKind.male),
        isNot(BodySilhouette.assetFor(BodySilhouetteKind.female)));
  });

  testWidgets('child outline renders with bounded water fill', (tester) async {
    for (final water in [0.0, 54.3, 100.0, 120.0, double.nan]) {
      await tester.pumpWidget(MaterialApp(
        home: Center(child: SizedBox(width: 130, height: 240,
          child: BodySilhouette(waterPercent: water, sex: 'F', age: 10))),
      ));
      final custom = tester.widget<CustomPaint>(
        find.byKey(const ValueKey('silhouette-child')));
      final painter = custom.painter! as ChildSilhouettePainter;
      expect(painter.fillFraction, inInclusiveRange(0.0, 1.0));
      expect(tester.takeException(), isNull);
    }
  });
}
