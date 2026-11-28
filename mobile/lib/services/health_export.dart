import 'dart:io';
import 'package:flutter/services.dart';
import '../database/database_helper.dart';

class HealthExport {
  static const _channel = MethodChannel('com.bioscale/health');
  static Future<void> _queue = Future.value();

  static Future<bool> authorize() async =>
      await _channel.invokeMethod<bool>('authorize') ?? false;

  // Serialize drains so a new weighing during an export is also picked up.
  static Future<void> sync() {
    if (!Platform.isIOS) return Future.value();
    final work = _queue.then((_) => _drain());
    _queue = work.catchError((Object _) {});
    return work;
  }

  static Future<void> _drain() async {
    final db = DatabaseHelper.instance;
    while (true) {
      final row = await db.nextHealthMeasurement();
      if (row == null) return;
      await _channel.invokeMethod<void>('save', {
        'sync_id': "bioscale.${row['user_id']}.${row['id']}.${row['measured_ms']}",
        'measured_ms': row['measured_ms'],
        for (final key in ['weight_kg', 'bmi', 'body_fat_percent', 'fat_free_mass_kg'])
          if (row[key] != null) key: row[key],
      });
      await db.finishHealthMeasurement(row['id'] as int);
    }
  }
}
