import 'dart:async';

import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';

/// Singleton helper for the local SQLite database.
///
/// Tables mirror the Python SQLAlchemy models used by the BioScale backend.
class DatabaseHelper {
  DatabaseHelper._init();

  static final DatabaseHelper instance = DatabaseHelper._init();

  static Database? _database;

  Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDB('bioscale.db');
    return _database!;
  }

  // ── Initialization ─────────────────────────────────────────────────────

  Future<Database> _initDB(String fileName) async {
    final dbPath = await getDatabasesPath();
    final path = join(dbPath, fileName);
    return openDatabase(
      path,
      version: 6,
      onUpgrade: (db, oldVersion, _) async {
        if (oldVersion < 2) await _createHealthTables(db);
        if (oldVersion < 3) await _addTracking(db);
        if (oldVersion < 4) await _addCloudSync(db);
        if (oldVersion < 5) await _addHistoryDeletionGuard(db);
        if (oldVersion < 6) await _singleProfile(db, resetLegacy: true);
      },
      onCreate: _createDB,
    );
  }

  Future<void> _createDB(Database db, int version) async {
    await db.execute('''
      CREATE TABLE users (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        sex TEXT NOT NULL,
        age INTEGER NOT NULL,
        height_cm REAL NOT NULL,
        waist_cm REAL,
        hip_cm REAL,
        activity_level TEXT NOT NULL DEFAULT 'moderate',
        created_at TEXT NOT NULL DEFAULT (datetime('now')),
        updated_at TEXT NOT NULL DEFAULT (datetime('now')),
        is_active INTEGER NOT NULL DEFAULT 1,
        language TEXT NOT NULL DEFAULT 'en'
      )
    ''');

    await db.execute('''
      CREATE TABLE ble_devices (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        mac_address TEXT NOT NULL,
        name TEXT,
        protocol_version TEXT,
        last_seen TEXT,
        is_preferred INTEGER NOT NULL DEFAULT 0
      )
    ''');

    await db.execute('''
      CREATE TABLE measurements (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        user_id INTEGER NOT NULL,
        device_id INTEGER,
        measured_at TEXT NOT NULL DEFAULT (datetime('now')),
        weight_kg REAL NOT NULL,
        impedance INTEGER,
        bmi REAL,
        body_fat_percent REAL,
        muscle_mass_percent REAL,
        body_water_percent REAL,
        bone_mass_kg REAL,
        visceral_fat REAL,
        bmr REAL,
        tdee REAL,
        metabolic_age INTEGER,
        protein_percent REAL,
        fat_free_mass_kg REAL,
        smm_kg REAL,
        lbm_kg REAL,
        impedance_index REAL,
        body_score INTEGER,
        ideal_weight_kg REAL,
        ffmi REAL,
        smi REAL,
        subcutaneous_fat_kg REAL,
        whr REAL,
        whtr REAL,
        notes TEXT,
        raw_data_hex TEXT,
        source TEXT,
        created_at TEXT NOT NULL DEFAULT (datetime('now')),
        FOREIGN KEY (user_id) REFERENCES users (id) ON DELETE CASCADE,
        FOREIGN KEY (device_id) REFERENCES ble_devices (id) ON DELETE SET NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE goals (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        user_id INTEGER NOT NULL,
        metric TEXT NOT NULL,
        target_value REAL NOT NULL,
        target_date TEXT,
        created_at TEXT NOT NULL DEFAULT (datetime('now')),
        achieved_at TEXT,
        FOREIGN KEY (user_id) REFERENCES users (id) ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE TABLE fasting_sessions (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        user_id INTEGER NOT NULL,
        protocol TEXT NOT NULL,
        started_at TEXT NOT NULL,
        ended_at TEXT,
        target_hours REAL NOT NULL,
        completed INTEGER NOT NULL DEFAULT 0,
        FOREIGN KEY (user_id) REFERENCES users (id) ON DELETE CASCADE
      )
    ''');

    await _createHealthTables(db);

    await _addTracking(db);
    await _addCloudSync(db);
    await _addHistoryDeletionGuard(db);
    await _singleProfile(db, resetLegacy: false);

    // Indexes for common queries
    await db.execute(
        'CREATE INDEX idx_measurements_user ON measurements (user_id)');
    await db.execute(
        'CREATE INDEX idx_measurements_date ON measurements (measured_at)');
    await db.execute('CREATE INDEX idx_goals_user ON goals (user_id)');
    await db.execute(
        'CREATE INDEX idx_fasting_user ON fasting_sessions (user_id)');
  }

  Future<void> _createHealthTables(Database db) async {
    await db.execute('CREATE TABLE health_profile (slot INTEGER PRIMARY KEY CHECK(slot = 1), user_id INTEGER NOT NULL)');
    await db.execute('CREATE TABLE health_pending (measurement_id INTEGER PRIMARY KEY, measured_ms INTEGER NOT NULL)');
  }

  Future<void> _addTracking(Database db) async {
    await db.execute('ALTER TABLE measurements ADD COLUMN health_saved INTEGER NOT NULL DEFAULT 0');
    await db.execute('ALTER TABLE users ADD COLUMN google_id TEXT');
    await db.execute('CREATE UNIQUE INDEX idx_users_google ON users(google_id)');
  }

  Future<void> _addCloudSync(Database db) async {
    for (final table in ['users', 'measurements', 'goals', 'fasting_sessions']) {
      await db.execute('ALTER TABLE $table ADD COLUMN sync_id TEXT');
      await db.execute('UPDATE $table SET sync_id = lower(hex(randomblob(16))) WHERE sync_id IS NULL');
      await db.execute('CREATE UNIQUE INDEX idx_${table}_sync ON $table(sync_id)');
      await db.execute('''CREATE TRIGGER sync_id_$table AFTER INSERT ON $table
        WHEN NEW.sync_id IS NULL BEGIN
          UPDATE $table SET sync_id = lower(hex(randomblob(16))) WHERE id = NEW.id;
        END''');
    }
    await db.execute('''CREATE TABLE cloud_state (
      slot INTEGER PRIMARY KEY CHECK(slot = 1), owner TEXT NOT NULL,
      enabled INTEGER NOT NULL DEFAULT 0, baseline TEXT NOT NULL DEFAULT '{}'
    )''');
  }

  Future<void> _addHistoryDeletionGuard(Database db) async {
    await db.execute('ALTER TABLE users ADD COLUMN history_cleared_ms INTEGER NOT NULL DEFAULT 0');
    await db.execute('CREATE TABLE cloud_deleted_measurements (sync_id TEXT PRIMARY KEY)');
  }

  Future<void> _singleProfile(Database db, {required bool resetLegacy}) async {
    if (resetLegacy) {
      // Explicit product migration: old family profiles are not reassigned.
      for (final table in ['health_pending', 'health_profile', 'fasting_sessions',
          'goals', 'measurements', 'users', 'cloud_deleted_measurements', 'cloud_state']) {
        await db.delete(table);
      }
    }
    await db.execute('ALTER TABLE users ADD COLUMN personal_profile INTEGER NOT NULL DEFAULT 1 CHECK(personal_profile = 1)');
    await db.execute('CREATE UNIQUE INDEX idx_single_personal_profile ON users ((1))');
  }

  Future<({double? current, double? previous})> weeklyTrend(int userId) async {
    final db = await database;
    final now = DateTime.now();
    String boundary(int days) => DateTime(now.year, now.month, now.day + days).toIso8601String().substring(0, 10);
    final rows = await db.rawQuery('''
      SELECT AVG(CASE WHEN day >= ? THEN kg END) AS current,
             AVG(CASE WHEN day < ? THEN kg END) AS previous
      FROM (SELECT substr(measured_at, 1, 10) AS day, AVG(weight_kg) AS kg
            FROM measurements WHERE user_id = ? AND measured_at >= ? AND measured_at < ?
            GROUP BY day)
    ''', [boundary(-6), boundary(-6), userId, boundary(-13), boundary(1)]);
    return (current: rows.first['current'] as double?, previous: rows.first['previous'] as double?);
  }

  Future<int?> healthProfileId() async {
    final db = await database;
    final rows = await db.query('health_profile');
    return rows.isEmpty ? null : rows.first['user_id'] as int;
  }

  Future<void> setHealthProfile(int userId, bool enabled) async {
    final db = await database;
    await db.transaction((txn) async {
      if (enabled) {
        await txn.insert('health_profile', {'slot': 1, 'user_id': userId});
      } else {
        final removed = await txn.delete('health_profile', where: 'user_id = ?', whereArgs: [userId]);
        if (removed > 0) await txn.delete('health_pending');
      }
    });
  }

  Future<Map<String, dynamic>?> nextHealthMeasurement(int afterId) async {
    final db = await database;
    final rows = await db.rawQuery('''
      SELECT m.*, p.measured_ms FROM health_pending p
      JOIN measurements m ON m.id = p.measurement_id
      JOIN health_profile h ON h.user_id = m.user_id
      WHERE p.measurement_id > ? ORDER BY p.measurement_id LIMIT 1
    ''', [afterId]);
    return rows.isEmpty ? null : rows.first;
  }

  Future<void> finishHealthMeasurement(int id) async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.update('measurements', {'health_saved': 1}, where: 'id = ?', whereArgs: [id]);
      await txn.delete('health_pending', where: 'measurement_id = ?', whereArgs: [id]);
    });
  }

  // ── User CRUD ──────────────────────────────────────────────────────────

  Future<int> insertUser(Map<String, dynamic> user) async {
    final db = await database;
    return db.insert('users', {...user, 'personal_profile': 1, 'is_active': 1});
  }

  Future<List<Map<String, dynamic>>> getUsers() async {
    final db = await database;
    return db.query('users', orderBy: 'name ASC');
  }

  Future<Map<String, dynamic>?> getUser(int id) async {
    final db = await database;
    final rows = await db.query('users', where: 'id = ?', whereArgs: [id], limit: 1);
    return rows.isEmpty ? null : rows.first;
  }

  Future<Map<String, dynamic>?> getActiveUser() async {
    final db = await database;
    final results = await db.query(
      'users',
      where: 'is_active = ?',
      whereArgs: [1],
      limit: 1,
    );
    return results.isNotEmpty ? results.first : null;
  }

  Future<void> setActiveUser(int userId) async {
    final db = await database;
    await db.transaction((txn) async {
      // Deactivate all users
      await txn.update('users', {'is_active': 0});
      // Activate the chosen user
      await txn.update(
        'users',
        {'is_active': 1},
        where: 'id = ?',
        whereArgs: [userId],
      );
    });
  }

  Future<void> updateUser(int id, Map<String, dynamic> data) async {
    final db = await database;
    data['updated_at'] = DateTime.now().toIso8601String();
    await db.update('users', data, where: 'id = ?', whereArgs: [id]);
  }

  // ── Measurement CRUD ───────────────────────────────────────────────────

  Future<int> insertMeasurement(Map<String, dynamic> m) async {
    final db = await database;
    return db.transaction((txn) async {
      final id = await txn.insert('measurements', m);
      final measuredAt = DateTime.tryParse(m['measured_at']?.toString() ?? '') ?? DateTime.now();
      await txn.rawInsert('''
        INSERT INTO health_pending (measurement_id, measured_ms)
        SELECT ?, ? FROM health_profile WHERE user_id = ?
      ''', [id, measuredAt.millisecondsSinceEpoch, m['user_id']]);
      return id;
    });
  }

  Future<List<Map<String, dynamic>>> getMeasurements(
    int userId, {
    int limit = 100,
  }) async {
    final db = await database;
    return db.query(
      'measurements',
      where: 'user_id = ?',
      whereArgs: [userId],
      orderBy: 'measured_at DESC',
      limit: limit,
    );
  }

  Future<Map<String, dynamic>?> getMeasurement(int id) async {
    final db = await database;
    final results = await db.query(
      'measurements',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    return results.isNotEmpty ? results.first : null;
  }

  Future<void> deleteMeasurement(int id) async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.rawInsert('INSERT OR IGNORE INTO cloud_deleted_measurements(sync_id) SELECT sync_id FROM measurements WHERE id = ?', [id]);
      await txn.delete('health_pending', where: 'measurement_id = ?', whereArgs: [id]);
      await txn.delete('measurements', where: 'id = ?', whereArgs: [id]);
    });
  }

  // ── Goal CRUD ──────────────────────────────────────────────────────────

  Future<int> insertGoal(Map<String, dynamic> goal) async {
    final db = await database;
    return db.insert('goals', goal);
  }

  Future<List<Map<String, dynamic>>> getGoals(int userId) async {
    final db = await database;
    return db.query(
      'goals',
      where: 'user_id = ?',
      whereArgs: [userId],
      orderBy: 'created_at DESC',
    );
  }

  Future<void> updateGoal(int id, Map<String, dynamic> data) async {
    final db = await database;
    await db.update('goals', data, where: 'id = ?', whereArgs: [id]);
  }

  Future<void> deleteGoal(int id) async {
    final db = await database;
    await db.delete('goals', where: 'id = ?', whereArgs: [id]);
  }

  // ── Export & Cleanup ───────────────────────────────────────────────────

  /// Export all measurements for a user as a CSV string.
  Future<String> exportCsv(int userId) async {
    final db = await database;
    final rows = await db.query(
      'measurements',
      where: 'user_id = ?',
      whereArgs: [userId],
      orderBy: 'measured_at ASC',
    );

    if (rows.isEmpty) return '';

    final columns = rows.first.keys.where((key) => key != 'sync_id').toList();
    final header = columns.join(',');
    final lines = <String>[header];
    for (final row in rows) {
      final values = columns.map((key) { final v = row[key];
        if (v == null) return '';
        final s = v.toString();
        // Escape values that contain commas or quotes
        if (s.contains(',') || s.contains('"')) {
          return '"${s.replaceAll('"', '""')}"';
        }
        return s;
      }).join(',');
      lines.add(values);
    }
    return lines.join('\n');
  }

  /// Delete all measurements for a user.
  Future<void> clearHistory(int userId) async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.rawUpdate('UPDATE users SET history_cleared_ms = MAX(history_cleared_ms, ?) WHERE id = ?', [DateTime.now().millisecondsSinceEpoch, userId]);
      await txn.rawInsert('INSERT OR IGNORE INTO cloud_deleted_measurements(sync_id) SELECT sync_id FROM measurements WHERE user_id = ?', [userId]);
      await txn.rawDelete('DELETE FROM health_pending WHERE measurement_id IN (SELECT id FROM measurements WHERE user_id = ?)', [userId]);
      await txn.delete('measurements', where: 'user_id = ?', whereArgs: [userId]);
    });
  }

  /// Drop and recreate all tables (factory reset).
  Future<void> deleteAllData() async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.delete('health_pending');
      await txn.delete('health_profile');
      await txn.delete('fasting_sessions');
      await txn.delete('goals');
      await txn.delete('measurements');
      await txn.delete('ble_devices');
      await txn.delete('users');
      await txn.delete('cloud_deleted_measurements');
      await txn.update('cloud_state', {'enabled': 0, 'baseline': '{}'}, where: 'slot = 1');
    });
  }

  /// Close the database connection.
  Future<void> close() async {
    final db = await database;
    await db.close();
    _database = null;
  }
}
