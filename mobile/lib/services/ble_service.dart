import 'dart:async';
import 'dart:typed_data';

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

  const BleState({
    this.status = BleStatus.idle,
    this.weightKg,
    this.impedance,
    this.isStable = false,
    this.isFinalBia = false,
    this.deviceName,
    this.errorMessage,
  });

  BleState copyWith({
    BleStatus? status,
    double? weightKg,
    int? impedance,
    bool? isStable,
    bool? isFinalBia,
    String? deviceName,
    String? errorMessage,
  }) {
    return BleState(
      status: status ?? this.status,
      weightKg: weightKg ?? this.weightKg,
      impedance: impedance ?? this.impedance,
      isStable: isStable ?? this.isStable,
      isFinalBia: isFinalBia ?? this.isFinalBia,
      deviceName: deviceName ?? this.deviceName,
      errorMessage: errorMessage ?? this.errorMessage,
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

class BleService {
  final _stateController = StreamController<BleState>.broadcast();
  Stream<BleState> get stateStream => _stateController.stream;

  StreamSubscription<List<ScanResult>>? _scanSubscription;
  StreamSubscription<BluetoothConnectionState>? _connectionSubscription;
  List<StreamSubscription<List<int>>>? _charSubscriptions;

  BluetoothDevice? _connectedDevice;
  String? _deviceId;
  late final _reading = ScaleReading((weight, impedance) {
    _emit(BleState(status: BleStatus.complete, weightKg: weight,
        impedance: impedance, isStable: true, isFinalBia: impedance != null,
        deviceName: _currentState.deviceName));
  });
  BleState _currentState = const BleState();

  // ── Public API ─────────────────────────────────────────────────────────

  /// Start scanning for compatible Chipsea / OKOK scales.
  Future<void> startScan() async {
    try {
      await stopScan();
      // Check adapter state
      final adapterState = await FlutterBluePlus.adapterState.first;
      if (adapterState != BluetoothAdapterState.on) {
        _emit(const BleState(
          status: BleStatus.error,
          errorMessage: 'Bluetooth is not enabled.',
        ));
        return;
      }

      _emit(const BleState(status: BleStatus.scanning));

      // Stop any ongoing scan
      await FlutterBluePlus.stopScan();

      // Listen to scan results
      _scanSubscription?.cancel();
      _scanSubscription = FlutterBluePlus.onScanResults.listen(
        _onScanResults,
        onError: (Object error) {
          debugPrint('BleService scan error: $error');
          _emit(BleState(
            status: BleStatus.error,
            errorMessage: error.toString(),
          ));
        },
      );

      // Begin scanning
      await FlutterBluePlus.startScan(
        timeout: const Duration(seconds: 30),
        continuousUpdates: true,
      );
    } catch (e) {
      _emit(BleState(
        status: BleStatus.error,
        errorMessage: e.toString(),
      ));
    }
  }

  /// Stop scanning and disconnect any connected device.
  Future<void> stopScan() async {
    await FlutterBluePlus.stopScan();
    await _scanSubscription?.cancel();
    _scanSubscription = null;
    await _disconnect();
    _reading.reset();
    _deviceId = null;
    _emit(const BleState(status: BleStatus.idle));
  }

  /// Release all resources.
  void dispose() {
    _reading.reset();
    _scanSubscription?.cancel();
    _connectionSubscription?.cancel();
    _cancelCharSubscriptions();
    _connectedDevice?.disconnect();
    _stateController.close();
  }

  // ── Scan handling ──────────────────────────────────────────────────────

  void _onScanResults(List<ScanResult> results) {
    if (_currentState.status == BleStatus.complete) return;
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
          _handleBroadcast(broadcast, result.device);
          return;
        }
      }

      // 2) Check device name for GATT connection
      final name = result.advertisementData.advName;
      if (_deviceId == null && name.isNotEmpty && _matchesPrefix(name)) {
        _deviceId = id;
        _onDeviceFound(result.device, name);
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
    ));
  }

  // ── GATT connection ────────────────────────────────────────────────────

  Future<void> _onDeviceFound(BluetoothDevice device, String name) async {
    _emit(BleState(status: BleStatus.found, deviceName: name));

    // Stop scanning before connecting
    await FlutterBluePlus.stopScan();
    await _scanSubscription?.cancel();
    _scanSubscription = null;

    try {
      _connectedDevice = device;

      // Monitor connection state
      _connectionSubscription?.cancel();
      _connectionSubscription =
          device.connectionState.listen((state) async {
        if (state == BluetoothConnectionState.disconnected) {
          debugPrint('BleService: device disconnected');
          _cancelCharSubscriptions();
        }
      });

      await device.connect(timeout: const Duration(seconds: 10));
      await _discoverAndSubscribe(device);
    } catch (e) {
      debugPrint('BleService connect error: $e');
      _emit(BleState(
        status: BleStatus.error,
        deviceName: name,
        errorMessage: 'Connection failed: $e',
      ));
    }
  }

  Future<void> _discoverAndSubscribe(BluetoothDevice device) async {
    final services = await device.discoverServices();
    _charSubscriptions = [];

    for (final service in services) {
      // ── V1 (FFF0) ────────────────────────────────────────────────────
      if (service.uuid == BleConstants.chipseaServiceUuid) {
        for (final char in service.characteristics) {
          if (char.uuid == BleConstants.chipseaNotifyCharUuid) {
            await char.setNotifyValue(true);
            _charSubscriptions!.add(
              char.onValueReceived.listen((value) {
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
            _charSubscriptions!.add(
              char.onValueReceived.listen((value) {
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
            _charSubscriptions!.add(
              char.onValueReceived.listen((value) {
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
    if (_currentState.status == BleStatus.complete || _deviceId == null) return;
    final weight = state.weightKg;
    if (weight == null || weight <= 0) return;
    _emit(state.copyWith(status: state.isStable ? BleStatus.stable : BleStatus.measuring));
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
    _connectionSubscription?.cancel();
    _connectionSubscription = null;
    _cancelCharSubscriptions();
    try {
      await _connectedDevice?.disconnect();
    } catch (_) {}
    _connectedDevice = null;
  }
}
