import 'dart:io';
import 'dart:convert';
import 'package:flutter/services.dart';
import '../database/database_helper.dart';

class HealthExport {
  static const _channel = MethodChannel('com.bioscale/health');
  static Future<void> _queue = Future.value();

  static Future<bool> authorize() async =>
      await _channel.invokeMethod<bool>('authorize') ?? false;

  // The Shortcuts app writes to Health using its own permissions. Do not
  // treat launching a shortcut as evidence that a sample was written.
  static String shortcutInput(Map<String, dynamic> row) {
    final weight = row['weight_kg'];
    final date = DateTime.tryParse(row['measured_at']?.toString() ?? '');
    if (weight is! num || !weight.isFinite || weight <= 0 || date == null) {
      throw const FormatException('Invalid weight or measurement date');
    }
    return jsonEncode({'weight_kg': weight, 'date': date.toUtc().toIso8601String()});
  }

  static Future<void> openShortcut(Map<String, dynamic> row) =>
      _channel.invokeMethod<void>('openShortcut', shortcutInput(row));

  // Serialize drains so a new weighing during an export is also picked up.
  static Future<void> sync() {
    if (!Platform.isIOS) return Future.value();
    final work = _queue.then((_) => _drain());
    _queue = work.catchError((Object _) {});
    return work;
  }

  static Map<String, dynamic> quantities(Map<String, dynamic> row) {
    final hasImpedance = ((row['impedance'] as num?) ?? 0) > 0;
    return {
      if (row['weight_kg'] != null) 'weight_kg': row['weight_kg'],
      if (hasImpedance)
        for (final key in ['bmi', 'body_fat_percent', 'fat_free_mass_kg'])
          if (row[key] != null) key: row[key],
    };
  }

  static Future<void> _drain() async {
    final db = DatabaseHelper.instance;
    var afterId = 0;
    PlatformException? denied;
    while (true) {
      final row = await db.nextHealthMeasurement(afterId);
      if (row == null) break;
      afterId = row['id'] as int;
      try {
        await _channel.invokeMethod<void>('save', {
          'sync_id': "bioscale.${row['user_id']}.${row['id']}.${row['measured_ms']}",
          'measured_ms': row['measured_ms'],
          ...quantities(row),
        });
        await db.finishHealthMeasurement(afterId);
      } on PlatformException catch (error) {
        if (error.code != 'denied') rethrow;
        // A weight-only row may be denied while later fat samples are allowed.
        denied = error;
      }
    }
    if (denied != null) throw denied;
  }
}
