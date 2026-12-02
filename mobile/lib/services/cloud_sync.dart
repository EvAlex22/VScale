import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:sqflite/sqflite.dart';
import '../database/database_helper.dart';

typedef CloudRecords = Map<String, dynamic>;

/// Compare structured records independent of JSON property order.
dynamic _canonical(dynamic value) {
  if (value is Map) {
    final keys = value.keys.cast<String>().toList()..sort();
    return {for (final key in keys) key: _canonical(value[key])};
  }
  if (value is List) return value.map(_canonical).toList();
  if (value is double && value.isFinite && value == value.truncateToDouble()) return value.toInt();
  return value;
}
String canonicalJson(dynamic value) => jsonEncode(_canonical(value));

class CloudConflict implements Exception {
  const CloudConflict();
}

/// The explicit history cutoff is monotonic across devices. It survives an
/// empty history, interrupted sync, and cloud snapshots from older clients.
int _cutoff(dynamic record) {
  if (record is! Map || record['kind'] != 'users') return 0;
  final data = record['data'];
  final value = data is Map ? data['history_cleared_ms'] : null;
  return value is int && value > 0 ? value : 0;
}

Map<String, dynamic> _userData(dynamic record) =>
    Map<String, dynamic>.from(record['data'] as Map);

dynamic _mergeRecord(dynamic base, dynamic local, dynamic remote) {
  final b = canonicalJson(base), l = canonicalJson(local), r = canonicalJson(remote);
  if (l != b && r != b && l != r) throw const CloudConflict();
  return l != b ? local : remote;
}

dynamic _mergeUser(dynamic base, dynamic local, dynamic remote) {
  if (local == null || remote == null || base == null) {
    dynamic withoutCutoff(dynamic record) {
      if (record == null) return null;
      final data = _userData(record)..remove('history_cleared_ms');
      return {'kind':'users','data':data};
    }
    final result = _mergeRecord(withoutCutoff(base), withoutCutoff(local), withoutCutoff(remote));
    if (result == null) return null;
    return {'kind': 'users', 'data': {..._userData(result),
      'history_cleared_ms': [_cutoff(base), _cutoff(local), _cutoff(remote)].reduce((a,b) => a > b ? a : b)}};
  }
  final b = _userData(base), l = _userData(local), r = _userData(remote);
  final data = <String,dynamic>{};
  for (final key in {...b.keys, ...l.keys, ...r.keys}) {
    if (key == 'history_cleared_ms') continue;
    data[key] = _mergeRecord(b[key], l[key], r[key]);
  }
  data['history_cleared_ms'] = [_cutoff(base), _cutoff(local), _cutoff(remote)].reduce((a,b) => a > b ? a : b);
  return {'kind':'users','data':data};
}

bool _isMeasurement(dynamic value) => value is Map && value['kind'] == 'measurements';
bool _isUser(dynamic value) => value is Map && value['kind'] == 'users';

bool _beforeClear(dynamic record, CloudRecords users) {
  if (!_isMeasurement(record)) return false;
  final data = record['data'] as Map;
  final cutoff = _cutoff(users[data['owner']]);
  if (cutoff == 0) return false;
  final time = DateTime.tryParse(data['measured_at']?.toString() ?? '');
  return time != null && time.millisecondsSinceEpoch <= cutoff;
}

/// Three-way merge. Explicit deletes win over stale measurement snapshots;
/// other divergent edits are never silently overwritten.
CloudRecords mergeCloudRecords(CloudRecords base, CloudRecords local, CloudRecords remote,
    {Set<String> deletedMeasurementIds = const {}}) {
  final merged = <String, dynamic>{};
  final ids = {...base.keys, ...local.keys, ...remote.keys};
  bool userId(String id) => [base[id],local[id],remote[id]].any(_isUser);
  for (final id in ids.where(userId)) {
    final item = _mergeUser(base[id], local[id], remote[id]);
    if (item != null) merged[id] = item;
  }
  for (final id in ids.where((id) => !userId(id))) {
    final candidates = [base[id],local[id],remote[id]];
    if (candidates.any(_isMeasurement) &&
        (deletedMeasurementIds.contains(id) || candidates.any((r) => _beforeClear(r, merged)))) continue;
    final item = _mergeRecord(base[id],local[id],remote[id]);
    if (item != null) merged[id] = item;
  }
  for (final record in merged.values) {
    final item = record as Map;
    if (item['kind'] != 'users') {
      final owner = (item['data'] as Map)['owner'];
      if (merged[owner]?['kind'] != 'users') throw const CloudConflict();
    }
  }
  return merged;
}

/// Only personal-mode records may be restored. Legacy family profiles are
/// deliberately excluded. Never merge two independently created personal IDs.
CloudRecords personalSnapshot(CloudRecords records, String subject) {
  final profiles = records.entries.where((e) => _isUser(e.value) &&
      _userData(e.value)['personal_profile'] == 1).toList();
  if (profiles.length > 1) throw const CloudConflict();
  if (profiles.isEmpty) return {};
  final profile = profiles.single;
  if (_userData(profile.value)['google_id'] != subject) throw const CloudConflict();
  return {
    profile.key: profile.value,
    for (final entry in records.entries)
      if (!_isUser(entry.value) && entry.value is Map &&
          (entry.value['data'] as Map)['owner'] == profile.key)
        entry.key: entry.value,
  };
}

class CloudSync {
  CloudSync._();
  static final instance = CloudSync._();
  static const _google = MethodChannel('com.bioscale/google');
  static final _endpoint = Uri.parse('https://vscale-api.alexandrovich.cc/v1/sync');
  final status = ValueNotifier<String>('cloud.disabled');
  final enabled = ValueNotifier<bool>(false);
  final dataVersion = ValueNotifier<int>(0);
  Future<void>? _running;
  bool _again = false;
  Timer? _timer;
  static const _tables = ['users', 'measurements', 'goals', 'fasting_sessions'];
  // Local IDs, BLE identifiers and Apple Health export state stay on-device.
  static const _fields = {
    'users': ['name','sex','age','height_cm','waist_cm','hip_cm','activity_level',
      'created_at','updated_at','language','google_id','history_cleared_ms','personal_profile'],
    'measurements': ['measured_at','weight_kg','impedance','bmi','body_fat_percent',
      'muscle_mass_percent','body_water_percent','bone_mass_kg','visceral_fat','bmr','tdee',
      'metabolic_age','protein_percent','fat_free_mass_kg','smm_kg','lbm_kg','impedance_index',
      'body_score','ideal_weight_kg','ffmi','smi','subcutaneous_fat_kg','whr','whtr','notes','source','created_at'],
    'goals': ['metric','target_value','target_date','created_at','achieved_at'],
    'fasting_sessions': ['protocol','started_at','ended_at','target_hours','completed'],
  };

  Future<Database> get _db => DatabaseHelper.instance.database;
  Future<Map<String, dynamic>?> _state(DatabaseExecutor db) async {
    final rows = await db.query('cloud_state', limit: 1);
    return rows.isEmpty ? null : rows.first;
  }

  Future<Map<String, String>?> _identity() async =>
      _google.invokeMapMethod<String, String>('cloudIdentity');

  Future<void> init() async {
    if (!Platform.isIOS) return;
    final state = await _state(await _db);
    enabled.value = state?['enabled'] == 1;
    _timer ??= Timer.periodic(const Duration(seconds: 45), (_) => unawaited(sync()));
    if (enabled.value) unawaited(sync());
  }

  /// Explicit opt-in binds this local family database to one verified Google
  /// account. A different account cannot upload or import this dataset.
  Future<void> enable() async {
    if (!Platform.isIOS) return;
    try {
      final identity = await _identity();
      if (identity == null) { status.value = 'cloud.signin'; return; }
      final subject = identity['sub']!;
      final db = await _db;
      await db.transaction((txn) async {
        final state = await _state(txn);
        if (state != null && state['owner'] != subject) throw const CloudConflict();
        final profiles = await txn.query('users', limit: 1);
        if (profiles.isNotEmpty) {
          final profile = profiles.single;
          final bound = profile['google_id'];
          if (bound != null && bound != subject) throw const CloudConflict();
          if (bound == null) await txn.update('users', {'google_id': subject}, where: 'id = ?', whereArgs: [profile['id']]);
        }
        if (state == null) {
          await txn.insert('cloud_state', {'slot': 1, 'owner': subject, 'enabled': 1});
        } else {
          await txn.update('cloud_state', {'enabled': 1}, where: 'slot = 1');
        }
      });
      enabled.value = true;
      await sync();
    } on CloudConflict {
      status.value = 'cloud.account';
    } on PlatformException catch (e) {
      status.value = e.code == 'cloud_config' ? 'cloud.config' : 'cloud.signin';
    } catch (_) {
      status.value = 'cloud.offline';
    }
  }

  Future<void> disable() async {
    enabled.value = false;
    final db = await _db;
    await db.update('cloud_state', {'enabled': 0}, where: 'slot = 1');
    await _running;
    status.value = 'cloud.disabled';
  }

  void localChanged() {
    dataVersion.value++;
    unawaited(sync());
  }

  Future<Set<String>> _deletedIds(DatabaseExecutor db) async =>
      (await db.query('cloud_deleted_measurements')).map((r) => r['sync_id'] as String).toSet();

  Future<void> sync() {
    if (!Platform.isIOS || !enabled.value) return Future.value();
    if (_running != null) { _again = true; return _running!; }
    final work = _run();
    _running = work.whenComplete(() {
      _running = null;
      if (_again) { _again = false; unawaited(sync()); }
    });
    return _running!;
  }

  Future<void> _run() async {
    status.value = 'cloud.syncing';
    try {
      final db = await _db;
      final state = await _state(db);
      if (state == null || state['enabled'] != 1 || !enabled.value) return;
      final identity = await _identity();
      if (identity == null) { status.value = 'cloud.signin'; return; }
      final subject = identity['sub']!;
      if (state['owner'] != subject) { status.value = 'cloud.account'; return; }
      final token = identity['token']!;
      final base = personalSnapshot(Map<String, dynamic>.from(jsonDecode(state['baseline'] as String) as Map), subject);
      final (local, deleted) = await db.transaction((txn) async =>
          (await _snapshot(txn), await _deletedIds(txn)));
      // Optimistic server revision protects concurrent devices. Retry a
      // changed revision by reading the latest remote state on the next pass.
      final remoteResponse = await _request('GET', token);
      final remote = Map<String, dynamic>.from(remoteResponse['records'] as Map);
      final revision = remoteResponse['revision'] as int;
      final merged = personalSnapshot(mergeCloudRecords(base, personalSnapshot(local, subject),
          personalSnapshot(remote, subject), deletedMeasurementIds: deleted), subject);
      if (!enabled.value) return;
      if (canonicalJson(merged) != canonicalJson(remote)) {
        await _request('PUT', token, {'revision': revision, 'records': merged});
      }
      if (!enabled.value) return;
      // If local writes happened while the network was in flight, preserve
      // them and retry. Never replace unacknowledged local changes.
      var changed = false;
      await db.transaction((txn) async {
        final current = await _state(txn);
        if (current?['owner'] != subject || current?['enabled'] != 1 || !enabled.value) return;
        final latest = await _snapshot(txn);
        final rebased = personalSnapshot(mergeCloudRecords(local, latest, merged,
            deletedMeasurementIds: await _deletedIds(txn)), subject);
        changed = canonicalJson(latest) != canonicalJson(rebased);
        if (changed) await _apply(txn, rebased);
        await txn.update('cloud_state', {'baseline': canonicalJson(merged)}, where: 'slot = 1');
        if (canonicalJson(rebased) != canonicalJson(merged)) _again = true;
      });
      if (changed) dataVersion.value++;
      status.value = enabled.value ? 'cloud.synced' : 'cloud.disabled';
    } on CloudConflict {
      status.value = 'cloud.conflict';
    } on PlatformException catch (e) {
      status.value = e.code == 'cloud_config' ? 'cloud.config' : 'cloud.signin';
    } on _RevisionChanged {
      status.value = 'cloud.retry';
    } on _CloudAuth {
      status.value = 'cloud.signin';
    } on _CloudSize {
      status.value = 'cloud.size';
    } catch (_) {
      // Never log the token, health records, or response payload.
      status.value = 'cloud.offline';
    }
  }

  Future<Map<String, dynamic>> _request(String method, String token, [Map<String,dynamic>? body]) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 12);
    try {
      final req = await client.openUrl(method, _endpoint).timeout(const Duration(seconds: 15));
      req.followRedirects = false;
      req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
      if (body != null) {
        final bytes = utf8.encode(jsonEncode(body));
        if (bytes.length > 1400000) throw const _CloudSize();
        req.headers.contentType = ContentType.json;
        req.add(bytes);
      }
      final response = await req.close().timeout(const Duration(seconds: 25));
      if (response.statusCode == 409) throw const _RevisionChanged();
      if (response.statusCode == 401 || response.statusCode == 403) throw const _CloudAuth();
      if (response.statusCode == 413) throw const _CloudSize();
      if (response.statusCode != 200) throw const HttpException('Cloud request failed');
      final data = await response.fold<List<int>>([], (bytes, chunk) {
        if (bytes.length + chunk.length > 1500000) throw const _CloudSize();
        return bytes..addAll(chunk);
      }).timeout(const Duration(seconds: 25));
      return Map<String, dynamic>.from(jsonDecode(utf8.decode(data)) as Map);
    } finally { client.close(force: true); }
  }

  Future<CloudRecords> _snapshot(DatabaseExecutor db) async {
    final result = <String, dynamic>{};
    final owners = <int,String>{};
    for (final table in _tables) {
      for (final row in await db.query(table)) {
        final id = row['sync_id'] as String;
        final data = <String, dynamic>{for (final key in _fields[table]!) key: row[key]};
        if (table == 'users') {
          owners[row['id'] as int] = id;
        } else {
          final owner = owners[row['user_id'] as int];
          if (owner == null) throw const CloudConflict();
          data['owner'] = owner;
        }
        result[id] = {'kind': table, 'data': data};
      }
    }
    return result;
  }

  Future<void> _apply(DatabaseExecutor db, CloudRecords records) async {
    final old = await _snapshot(db);
    final owners = <String,int>{};
    // Child deletes before parent deletes, keeping local HealthKit queue valid.
    for (final table in _tables.reversed) {
      for (final row in await db.query(table)) {
        final id = row['sync_id'] as String;
        if (records.containsKey(id)) continue;
        if (table == 'measurements') {
          await db.delete('health_pending', where: 'measurement_id = ?', whereArgs: [row['id']]);
        }
        if (table == 'users') {
          await db.delete('health_profile', where: 'user_id = ?', whereArgs: [row['id']]);
        }
        await db.delete(table, where: 'id = ?', whereArgs: [row['id']]);
      }
    }
    for (final table in _tables) {
      for (final entry in records.entries) {
        final item = entry.value as Map;
        if (item['kind'] != table) continue;
        final data = item['data'] as Map;
        final values = <String,dynamic>{for (final key in _fields[table]!) key: data[key]};
        final rows = await db.query(table, where: 'sync_id = ?', whereArgs: [entry.key], limit: 1);
        if (table != 'users') {
          final owner = owners[data['owner']];
          if (owner == null) throw const CloudConflict();
          values['user_id'] = owner;
        }
        int id;
        if (rows.isEmpty) {
          values['sync_id'] = entry.key;
          if (table == 'users') values['is_active'] = 0;
          // Imported historical measurements are not sent to Apple Health again.
          id = await db.insert(table, values);
        } else {
          id = rows.first['id'] as int;
          if (canonicalJson(old[entry.key]) != canonicalJson(item)) {
            await db.update(table, values, where: 'id = ?', whereArgs: [id]);
          }
        }
        if (table == 'users') owners[entry.key] = id;
      }
    }
    if (owners.isNotEmpty && (await db.query('users', where: 'is_active = 1', limit: 1)).isEmpty) {
      await db.update('users', {'is_active': 1}, where: 'id = ?', whereArgs: [owners.values.first]);
    }
  }
}
class _RevisionChanged implements Exception { const _RevisionChanged(); }
class _CloudAuth implements Exception { const _CloudAuth(); }
class _CloudSize implements Exception { const _CloudSize(); }
