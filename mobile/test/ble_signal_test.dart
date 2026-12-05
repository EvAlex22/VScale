import 'package:flutter_test/flutter_test.dart';
import 'package:bioscale_mobile/services/ble_service.dart';
void main() {
  test('live signal follows fresh samples, expires, and estimates only approximate range', () {
    final signal = BleSignalTracker();
    final t = DateTime.utc(2026,12,5);
    expect(signal.current(t), isNull);
    expect(signal.sample(-80,t), -80);
    final closer = signal.sample(-45,t.add(const Duration(milliseconds: 650)))!;
    expect(closer, greaterThan(-80));
    expect(closer, lessThan(-45));
    expect(signal.current(t.add(const Duration(seconds: 4))), isNull);
    expect(signal.sample(-59,t.add(const Duration(seconds: 5))), -59);
    expect(BleSignalTracker.estimateMeters(-59), closeTo(1, .001));
    expect(BleSignalTracker.estimateMeters(-80)!, greaterThan(BleSignalTracker.estimateMeters(-60)!));
    expect(BleSignalTracker.estimateMeters(null), isNull);
    expect(const BleState(rssi: -65).copyWith(clearRssi: true).rssi, isNull);
  });
  test('BLE bars represent actual RSSI and unknown is zero', () {
    expect(BleService.signalBars(null), 0);
    expect(BleService.signalBars(127), 0);
    expect(BleService.validRssi(0), isNull);
    expect(BleService.validRssi(-64), -64);
    expect(BleService.signalBars(-50), 4);
    expect(BleService.signalBars(-60), 3);
    expect(BleService.signalBars(-75), 2);
    expect(BleService.signalBars(-90), 1);
    expect(const BleState(rssi: -65).copyWith(status: BleStatus.measuring).rssi, -65);
  });
}
