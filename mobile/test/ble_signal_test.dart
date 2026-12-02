import 'package:flutter_test/flutter_test.dart';
import 'package:bioscale_mobile/services/ble_service.dart';
void main() {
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
