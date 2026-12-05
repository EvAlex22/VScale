import 'dart:async';
import 'dart:typed_data';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';

import 'ble_broadcast_decoder.dart';
import 'ble_constants.dart';
import 'ble_protocol_decoder.dart';
import 'scale_reading.dart';

// ─────────────────────────────────────────────────────────────────────────────
// State
// ─────────────────────────────────────────────────────────────────────────────

enum BleStatus { idle, scanning, found, measuring, stable, complete, error }

class BleState {
  final BleStatus status;
  final double? weightKg;
  final int? impedance;
  final bool isStable;
  final bool isFinalBia;
  final String? deviceName;
  final String? errorMessage;
  final int? rssi;

  const BleState({
    this.status = BleStatus.idle,
    this.weightKg,
    this.impedance,
    this.isStable = false,
    this.isFinalBia = false,
    this.deviceName,
    this.errorMessage,
    this.rssi,
  });

  BleState copyWith({
    BleStatus? status,
    double? weightKg,
    int? impedance,
    bool? isStable,
    bool? isFinalBia,
    String? deviceName,
    String? errorMessage,
    int? rssi,
    bool clearRssi = false,
  }) {
    return BleState(
      status: status ?? this.status,
      weightKg: weightKg ?? this.weightKg,
      impedance: impedance ?? this.impedance,
      isStable: isStable ?? this.isStable,
      isFinalBia: isFinalBia ?? this.isFinalBia,
      deviceName: deviceName ?? this.deviceName,
      errorMessage: errorMessage ?? this.errorMessage,
      rssi: clearRssi ? null : rssi ?? this.rssi,
    );
  }

  @override
  String toString() =>
      'BleState($status, weight=$weightKg, impedance=$impedance, '
      'stable=$isStable, bia=$isFinalBia, device=$deviceName)';
}

// ─────────────────────────────────────────────────────────────────────────────
// Service
// ─────────────────────────────────────────────────────────────────────────────

/// Signal samples are based only on received packets or GATT readRssi.
class BleSignalTracker {
  static const staleAfter = Duration(seconds: 3);
  double? _smoothed;
  DateTime? _last;

  int? sample(int raw, DateTime now) {
    if (BleService.validRssi(raw) == null) return current(now);
    if (current(now) == null) _smoothed = null;
    _smoothed = _smoothed == null ? raw.toDouble() : _smoothed! * .55 + raw * .45;
    _last = now;
    return _smoothed!.round();
  }

  int? current(DateTime now) =>
      _last == null || now.difference(_last!) >= staleAfter ? null : _smoothed?.round();

  void reset() { _last = null; _smoothed = null; }

  // Uncalibrated indoor path-loss model, not a physical range measurement.
  static double? estimateMeters(int? rssi, {double referenceAtOneMeter = -59, double exponent = 2.2}) {
    if (rssi == null || BleService.validRssi(rssi) == null || exponent <= 0) return null;
    return math.pow(10, (referenceAtOneMeter - rssi) / (10 * exponent))
        .toDouble().clamp(.2, 30.0).toDouble();
  }

  static String description(int? rssi) {
    final meters = estimateMeters(rssi);
    if (rssi == null || meters == null) return 'BLE —';
    final distance = meters >= 30 ? '30+ m' : '${meters.toStringAsFixed(meters < 10 ? 1 : 0)} m';
    return 'BLE $rssi dBm · ≈$distance';
  }
}

class BleService {
  final _stateController = StreamController<BleState>.broadcast();
  Stream<BleState> get stateStream => _stateController.stream;

  StreamSubscription<List<ScanResult>>? _scanSubscription;
  StreamSubscription<BluetoothConnectionState>? _connectionSubscription;
  List<StreamSubscription<List<int>>>? _charSubscriptions;

  BluetoothDevice? _connectedDevice;
  String? _deviceId;
  int? _rssi;
  final _signal = BleSignalTracker();
  Timer? _signalExpiry;
  int _session = 0;
  bool _starting = false;
  bool _optionsSet = false;
  bool _rssiReading = false;
  final Set<String> _gattAttempted = {};
  bool _connecting = false;
  bool _broadcastSeen = false;
  bool _active = false;
  Timer? _rssiTimer;
  Timer? _gattDelay;
  Timer? _deadline;
  Future<void>? _cleanup;
  static int? validRssi(int value) => value >= -127 && value < 0 ? value : null;
  static int signalBars(int? rssi) => rssi == null || validRssi(rssi) == null ? 0 : rssi >= -55 ? 4 : rssi >= -67 ? 3 : rssi >= -78 ? 2 : 1;
  late final _reading = ScaleReading((weight, impedance) {
    _emit(BleState(status: BleStatus.complete, weightKg: weight,
        impedance: impedance, isStable: true, isFinalBia: impedance != null,
        deviceName: _currentState.deviceName));
    _deadline?.cancel();
    _gattDelay?.cancel();
    _rssiTimer?.cancel();
    _active = false;
    _resetSignal();
    _cleanup = _stopRadio();
  });
  BleState _currentState = const BleState();

  // ── Public API ─────────────────────────────────────────────────────────

  Future<void> startScan() async {
    if (_starting || (_active && _currentState.status != BleStatus.complete)) return;
    _starting = true;
    final session = ++_session;
    _active = false;
    _resetSignal();
    _emit(const BleState(status: BleStatus.scanning));
    try {
      // Disable CoreBluetooth's automatic power alert before initializing the
      // adapter. A genuine permission refusal still requires user action.
      if (!_optionsSet) {
        await FlutterBluePlus.setOptions(showPowerAlert: false);
        _optionsSet = true;
      }
      BluetoothAdapterState? adapter;
      try {
        adapter = await FlutterBluePlus.adapterState
            .where((s) => s == BluetoothAdapterState.on ||
                s == BluetoothAdapterState.unauthorized ||
                s == BluetoothAdapterState.unavailable)
            .first.timeout(const Duration(seconds: 6));
      } on TimeoutException {
        adapter = await FlutterBluePlus.adapterState.first
            .timeout(const Duration(seconds: 2));
      }
      if (session != _session) return;
      if (adapter != BluetoothAdapterState.on) {
        _emit(const BleState(status: BleStatus.error, errorMessage: 'ble.adapter_off'));
        return;
      }
      await _cleanup;
      await _stopRadio();
      if (session != _session) return;
      _reading.reset();
      _deviceId = null;
      _resetSignal();
      _broadcastSeen = false;
      _gattAttempted.clear();
      _connecting = false;
      _active = true;
      _signalExpiry = Timer.periodic(const Duration(milliseconds: 500), (_) {
        if (!_active || session != _session) return;
        if (_rssi != null && _signal.current(DateTime.now()) == null) {
          _rssi = null;
          _emit(_currentState.copyWith(clearRssi: true));
        }
      });
      _deadline = Timer(const Duration(seconds: 45), () {
        if (session != _session || !_active || _currentState.status == BleStatus.complete) return;
        _active = false;
        _reading.reset();
        _emit(const BleState(status: BleStatus.error, errorMessage: 'ble.timeout'));
        _cleanup = _stopRadio();
      });
      // Transient CoreBluetooth errors during startup are not presented as
      // connection failures. Retry scanning without creating a new session.
      for (var attempt = 0; attempt < 3; attempt++) {
        if (!_active || session != _session) return;
        try { await _scan(session); break; }
        catch (_) {
          if (attempt == 2) rethrow;
          await Future<void>.delayed(const Duration(milliseconds: 700));
        }
      }
    } catch (e) {
      if (session == _session) {
        debugPrint('BLE scan setup: ${e.runtimeType}');
        _active = false;
        _deadline?.cancel();
        _emit(const BleState(status: BleStatus.error, errorMessage: 'ble.scan_failed'));
        await _stopRadio();
      }
    } finally {
      _starting = false;
    }
  }

  Future<void> _scan(int session) async {
    await _scanSubscription?.cancel();
    _scanSubscription = FlutterBluePlus.onScanResults.listen((results) {
      if (_active && session == _session) _onScanResults(results);
    }, onError: (Object error) {
      debugPrint('BLE scan stream: ${error.runtimeType}');
    });
    await FlutterBluePlus.startScan(continuousUpdates: true, oneByOne: true);
  }

  Future<void> _stopRadio() async {
    _resetSignal();
    _gattDelay?.cancel();
    _rssiTimer?.cancel();
    await _scanSubscription?.cancel();
    _scanSubscription = null;
    if (FlutterBluePlus.isScanningNow) {
      try { await FlutterBluePlus.stopScan(); } catch (_) {}
    }
    await _disconnect();
  }

  Future<void> stopScan() async {
    ++_session;
    _active = false;
    _deadline?.cancel();
    _reading.reset();
    await _cleanup;
    await _stopRadio();
    _deviceId = null;
    _rssi = null;
    _emit(const BleState(status: BleStatus.idle));
  }

  void dispose() {
    ++_session;
    _active = false;
    _deadline?.cancel();
    _reading.reset();
    unawaited(_stopRadio());
    _stateController.close();
  }

  void _resetSignal() {
    _signalExpiry?.cancel();
    _signalExpiry = null;
    _signal.reset();
    _rssi = null;
  }

  void _acceptRssi(int raw) {
    final next = _signal.sample(raw, DateTime.now());
    if (next != _rssi) {
      _rssi = next;
      _emit(_currentState.copyWith(rssi: next, clearRssi: next == null));
    }
  }

  // ── Scan handling ──────────────────────────────────────────────────────

  void _onScanResults(List<ScanResult> results) {
    if (!_active || _currentState.status == BleStatus.complete) return;
    for (final result in results.reversed) {
      final id = result.device.remoteId.str;
      if (_deviceId != null && _deviceId != id) continue;
      // 1) Try manufacturer data broadcast decoding (OKOK)
      final mfData = result.advertisementData.manufacturerData;
      for (final entry in mfData.entries) {
        final companyId = entry.key;
        final bytes = Uint8List.fromList(entry.value);
        final broadcast =
            BleBroadcastDecoder.decodeOkokBroadcast(companyId, bytes);
        if (broadcast != null) {
          _deviceId = id;
          _broadcastSeen = true;
          _gattDelay?.cancel();
          _acceptRssi(result.rssi);
          _handleBroadcast(broadcast, result.device);
          return;
        }
      }

      // 2) Check device name for GATT connection
      final name = result.advertisementData.advName.isNotEmpty
          ? result.advertisementData.advName : result.device.platformName;
      // The same OKOK header is present before the scale reports valid weight.
      final broadcastHeader = mfData.values.any((b) =>
          b.length == 13 && b[4] == 0x0A && b[5] == 0x01);
      if ((_deviceId == id) || broadcastHeader || (name.isNotEmpty && _matchesPrefix(name))) {
        _deviceId = id;
        _acceptRssi(result.rssi);
        if (broadcastHeader) {
          _broadcastSeen = true;
          _gattDelay?.cancel();
        }
        if (_currentState.status == BleStatus.scanning || _currentState.status == BleStatus.found) {
          _emit(BleState(status: BleStatus.found, deviceName: name, rssi: _rssi));
        } else {
          _emit(_currentState.copyWith(rssi: _rssi));
        }
        if (!_broadcastSeen && !_connecting && !_gattAttempted.contains(id) &&
            !(_gattDelay?.isActive ?? false)) {
          final session = _session;
          _gattDelay = Timer(const Duration(milliseconds: 1800), () {
            if (_active && session == _session && !_broadcastSeen) {
              unawaited(_onDeviceFound(result.device, name, session));
            }
          });
        }
        return;
      }
    }
  }

  bool _matchesPrefix(String name) {
    final lower = name.toLowerCase();
    return BleConstants.chipseaDeviceNamePrefixes
        .any((prefix) => lower.startsWith(prefix.toLowerCase()));
  }

  void _handleBroadcast(BroadcastResult broadcast, BluetoothDevice device) {
    final deviceName = device.advName.isNotEmpty ? device.advName : 'Unknown';

    _observe(BleState(
      status: broadcast.isFinalBia ? BleStatus.complete : BleStatus.measuring,
      weightKg: broadcast.weightKg,
      impedance:
          broadcast.impedance != null ? broadcast.impedance!.toInt() : null,
      isStable: broadcast.isStable,
      isFinalBia: broadcast.isFinalBia,
      deviceName: deviceName,
      rssi: _rssi,
    ));
  }

  // ── GATT connection ────────────────────────────────────────────────────

  Future<void> _onDeviceFound(BluetoothDevice device, String name, int session) async {
    if (_connecting || !_active || session != _session) return;
    _connecting = true;
    _gattAttempted.add(device.remoteId.str);
    try {
      if (FlutterBluePlus.isScanningNow) await FlutterBluePlus.stopScan();
      await _scanSubscription?.cancel();
      _scanSubscription = null;
      if (!_active || session != _session) return;
      _connectedDevice = device;
      await device.connect(timeout: const Duration(seconds: 8));
      if (!_active || session != _session) return;
      await _connectionSubscription?.cancel();
      var seenConnected = device.isConnected;
      _connectionSubscription = device.connectionState.listen((state) {
        if (state == BluetoothConnectionState.connected) seenConnected = true;
        if (seenConnected && state == BluetoothConnectionState.disconnected &&
            _active && session == _session && _currentState.status != BleStatus.complete) {
          _rssiTimer?.cancel();
          _cancelCharSubscriptions();
          if (_currentState.status != BleStatus.stable) unawaited(_resumeScan(session));
        }
      });
      // Poll immediately, not only after GATT discovery completes.
      unawaited(_pollRssi(device, session));
      _rssiTimer = Timer.periodic(const Duration(milliseconds: 650), (_) {
        unawaited(_pollRssi(device, session));
      });
      await _discoverAndSubscribe(device, session);
    } catch (e) {
      debugPrint('BLE GATT fallback: ${e.runtimeType}');
      if (_active && session == _session) await _resumeScan(session);
    } finally {
      _connecting = false;
    }
  }

  Future<void> _pollRssi(BluetoothDevice device, int session) async {
    if (_rssiReading || !_active || session != _session || !device.isConnected) return;
    _rssiReading = true;
    try {
      final signal = validRssi(await device.readRssi());
      if (signal != null && _active && session == _session && _currentState.status != BleStatus.complete) {
        _acceptRssi(signal);
      }
    } catch (_) {
      // RSSI is informational; an unavailable sample never interrupts weighing.
    } finally { _rssiReading = false; }
  }

  Future<void> _resumeScan(int session) async {
    if (!_active || session != _session || _currentState.status == BleStatus.complete) return;
    await _disconnect();
    if (!_active || session != _session) return;
    _reading.reset();
    _deviceId = null;
    _broadcastSeen = false;
    _signal.reset();
    _rssi = null;
    _emit(const BleState(status: BleStatus.scanning));
    try { await _scan(session); } catch (_) {}
  }

  Future<void> _discoverAndSubscribe(BluetoothDevice device, int session) async {
    final services = await device.discoverServices();
    if (!_active || session != _session) return;
    _charSubscriptions = [];

    for (final service in services) {
      // ── V1 (FFF0) ────────────────────────────────────────────────────
      if (service.uuid == BleConstants.chipseaServiceUuid) {
        for (final char in service.characteristics) {
          if (char.uuid == BleConstants.chipseaNotifyCharUuid) {
            await char.setNotifyValue(true);
            if (!_active || session != _session) return;
            _charSubscriptions!.add(
              char.onValueReceived.listen((value) {
                if (!_active || session != _session) return;
                final data = Uint8List.fromList(value);
                final result = BleProtocolDecoder.decodeChipseaV1(data);
                if (result != null) {
                  _observe(BleState(
                    status: BleStatus.complete,
                    weightKg: result.weightKg,
                    impedance: result.impedance,
                    isStable: true,
                    isFinalBia: result.impedance > 0,
                    deviceName: device.advName,
                  ));
                }
              }),
            );
          }
        }
      }

      // ── V2 (FFB0) ────────────────────────────────────────────────────
      if (service.uuid == BleConstants.chipseaV2ServiceUuid) {
        for (final char in service.characteristics) {
          // Weight characteristic
          if (char.uuid == BleConstants.chipseaV2WeightCharUuid) {
            await char.setNotifyValue(true);
            if (!_active || session != _session) return;
            _charSubscriptions!.add(
              char.onValueReceived.listen((value) {
                if (!_active || session != _session) return;
                final data = Uint8List.fromList(value);
                final result =
                    BleProtocolDecoder.decodeChipseaV2Weight(data);
                if (result != null) {
                  _observe(BleState(
                    status:
                        result.isStable ? BleStatus.stable : BleStatus.measuring,
                    weightKg: result.weightKg,
                    isStable: result.isStable,
                    deviceName: device.advName,
                  ));
                }
              }),
            );
          }

          // BIA characteristic
          if (char.uuid == BleConstants.chipseaV2BiaCharUuid) {
            await char.setNotifyValue(true);
            if (!_active || session != _session) return;
            _charSubscriptions!.add(
              char.onValueReceived.listen((value) {
                if (!_active || session != _session) return;
                final data = Uint8List.fromList(value);
                final result =
                    BleProtocolDecoder.decodeChipseaV2Bia(data);
                if (result != null) {
                  _observe(BleState(
                    status: BleStatus.complete,
                    weightKg: result.weightKg,
                    impedance: result.impedance,
                    isStable: true,
                    isFinalBia: true,
                    deviceName: device.advName,
                  ));
                }
              }),
            );
          }
        }
      }
    }
  }

  // ── Helpers ────────────────────────────────────────────────────────────

  void _observe(BleState state) {
    if (!_active || _currentState.status == BleStatus.complete || _deviceId == null) return;
    final weight = state.weightKg;
    if (weight == null || weight <= 0) return;
    _emit(state.copyWith(status: state.isStable ? BleStatus.stable : BleStatus.measuring, rssi: _rssi, clearRssi: _rssi == null));
    _reading.receive(weight, stable: state.isStable, impedance: state.impedance);
  }

  void _emit(BleState state) {
    _currentState = state;
    if (!_stateController.isClosed) {
      _stateController.add(state);
    }
  }

  BleState get currentState => _currentState;

  void _cancelCharSubscriptions() {
    if (_charSubscriptions != null) {
      for (final sub in _charSubscriptions!) {
        sub.cancel();
      }
      _charSubscriptions = null;
    }
  }

  Future<void> _disconnect() async {
    await _connectionSubscription?.cancel();
    _connectionSubscription = null;
    _cancelCharSubscriptions();
    try {
      if (_connectedDevice?.isConnected == true) await _connectedDevice?.disconnect();
    } catch (_) {}
    _connectedDevice = null;
  }
}
