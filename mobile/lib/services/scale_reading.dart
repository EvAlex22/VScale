import 'dart:async';

/// One stable result per scan, even when the scale repeats advertisements.
class ScaleReading {
  ScaleReading(this.onReady);

  final void Function(double weight, int? impedance) onReady;
  Timer? _timer;
  double? _weight;
  bool _finished = false;

  void receive(double weight, {required bool stable, int? impedance}) {
    if (_finished || !weight.isFinite || weight <= 0) return;
    if (impedance != null && impedance > 0 && stable) {
      _finish(weight, impedance);
    } else if (!stable) {
      _timer?.cancel();
      _weight = null;
    } else if (weight != _weight) {
      _timer?.cancel();
      _weight = weight;
      _timer = Timer(const Duration(seconds: 8), () => _finish(weight, null));
    }
  }

  void _finish(double weight, int? impedance) {
    _timer?.cancel();
    _finished = true;
    onReady(weight, impedance);
  }

  void reset() {
    _timer?.cancel();
    _weight = null;
    _finished = false;
  }
}
