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
