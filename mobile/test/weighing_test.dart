import 'package:flutter_test/flutter_test.dart';
import 'package:bioscale_mobile/services/scale_reading.dart';
import 'package:bioscale_mobile/services/health_export.dart';

void main() {
  testWidgets('stable weight is saved once after eight seconds', (tester) async {
    final samples = <(double, int?)>[];
    final reading = ScaleReading((w, i) => samples.add((w, i)));
    reading.receive(80, stable: true);
    await tester.pump(const Duration(seconds: 7));
    reading.receive(80, stable: true);
    expect(samples, isEmpty);
    await tester.pump(const Duration(seconds: 1));
    reading.receive(80, stable: true, impedance: 500);
    expect(samples, [(80.0, null)]);
  });

  testWidgets('instability cancels the timer and impedance wins before timeout', (tester) async {
    final samples = <(double, int?)>[];
    final reading = ScaleReading((w, i) => samples.add((w, i)));
    reading.receive(78, stable: true);
    reading.receive(79, stable: false);
    await tester.pump(const Duration(seconds: 9));
    expect(samples, isEmpty);
    reading.receive(80, stable: true);
    await tester.pump(const Duration(seconds: 6));
    reading.receive(80, stable: true, impedance: 475);
    await tester.pump(const Duration(seconds: 4));
    expect(samples, [(80.0, 475)]);
    reading.reset();
    reading.receive(65, stable: true);
    reading.reset();
    await tester.pump(const Duration(seconds: 9));
    expect(samples, hasLength(1));
  });

  test('older queued estimates without impedance export only weight', () {
    final row = {'weight_kg': 82, 'bmi': 23, 'body_fat_percent': 19, 'fat_free_mass_kg': 66};
    for (final impedance in [null, 0, -1]) {
      expect(HealthExport.quantities({...row, 'impedance': impedance}), {'weight_kg': 82});
    }
    expect(HealthExport.quantities({...row, 'impedance': 500}), row);
  });
}
