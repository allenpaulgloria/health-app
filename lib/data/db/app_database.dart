import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import '../models/models.dart';

class AppDatabase {
  static const int schemaVersion = 2;
  static const String dbFileName = 'vitallog.db';

  Database? _db;
  final Future<Database> Function()? _customOpener;

  AppDatabase({Future<Database> Function()? customOpener})
      : _customOpener = customOpener;

  Future<Database> get database async {
    if (_db != null && _db!.isOpen) return _db!;
    if (_customOpener != null) {
      _db = await _customOpener();
      return _db!;
    }
    final dbDir = await getDatabasesPath();
    final path = p.join(dbDir, dbFileName);
    _db = await openDatabase(
      path,
      version: schemaVersion,
      onConfigure: (db) async {
        await db.execute('PRAGMA foreign_keys = ON');
      },
      onCreate: _onCreate,
      onUpgrade: _onUpgrade,
    );
    return _db!;
  }

  static Future<void> createSchema(Database db) async {
    await db.execute('''
      CREATE TABLE user_settings (
        key TEXT PRIMARY KEY,
        value TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE foods (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        brand TEXT NOT NULL DEFAULT '',
        barcode TEXT,
        serving_size REAL NOT NULL DEFAULT 100,
        serving_unit TEXT NOT NULL DEFAULT '1 serving',
        calories REAL NOT NULL DEFAULT 0,
        protein REAL NOT NULL DEFAULT 0,
        carbs REAL NOT NULL DEFAULT 0,
        fat REAL NOT NULL DEFAULT 0,
        source TEXT NOT NULL DEFAULT 'custom',
        is_favorite INTEGER NOT NULL DEFAULT 0,
        last_used_at INTEGER
      )
    ''');
    await db.execute('CREATE INDEX idx_foods_name ON foods(name)');
    await db.execute('CREATE INDEX idx_foods_barcode ON foods(barcode)');

    await db.execute('''
      CREATE TABLE food_logs (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        date TEXT NOT NULL,
        meal_type TEXT NOT NULL,
        food_id INTEGER,
        food_name TEXT NOT NULL,
        serving_unit TEXT NOT NULL DEFAULT '1 serving',
        servings REAL NOT NULL DEFAULT 1,
        calories REAL NOT NULL DEFAULT 0,
        protein REAL NOT NULL DEFAULT 0,
        carbs REAL NOT NULL DEFAULT 0,
        fat REAL NOT NULL DEFAULT 0,
        logged_at INTEGER NOT NULL,
        FOREIGN KEY (food_id) REFERENCES foods(id) ON DELETE SET NULL
      )
    ''');
    await db.execute('CREATE INDEX idx_food_logs_date ON food_logs(date)');

    await db.execute('''
      CREATE TABLE fast_sessions (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        start_time INTEGER NOT NULL,
        end_time INTEGER,
        target_hours REAL NOT NULL DEFAULT 16,
        note TEXT NOT NULL DEFAULT ''
      )
    ''');
    await db.execute(
      'CREATE INDEX idx_fast_sessions_start ON fast_sessions(start_time DESC)',
    );

    await db.execute('''
      CREATE TABLE workouts (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        prep_seconds INTEGER NOT NULL DEFAULT 10,
        cooldown_seconds INTEGER NOT NULL DEFAULT 60,
        rounds INTEGER NOT NULL DEFAULT 1,
        rest_between_rounds_seconds INTEGER NOT NULL DEFAULT 45,
        updated_at INTEGER NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE workout_exercises (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        workout_id INTEGER NOT NULL,
        sort_order INTEGER NOT NULL,
        name TEXT NOT NULL,
        work_seconds INTEGER NOT NULL,
        rest_seconds INTEGER NOT NULL DEFAULT 15,
        FOREIGN KEY (workout_id) REFERENCES workouts(id) ON DELETE CASCADE
      )
    ''');
    await db.execute(
      'CREATE INDEX idx_workout_exercises_wid ON workout_exercises(workout_id, sort_order)',
    );

    await db.execute('''
      CREATE TABLE workout_logs (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        workout_id INTEGER,
        workout_name TEXT NOT NULL,
        completed_at INTEGER NOT NULL,
        total_duration_seconds INTEGER NOT NULL,
        FOREIGN KEY (workout_id) REFERENCES workouts(id) ON DELETE SET NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE weight_logs (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        weight_kg REAL NOT NULL,
        logged_at INTEGER NOT NULL,
        note TEXT NOT NULL DEFAULT ''
      )
    ''');
    await db.execute(
      'CREATE INDEX idx_weight_logs_time ON weight_logs(logged_at DESC)',
    );

    await createV2Tables(db);
  }

  static Future<void> createV2Tables(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS body_fat_logs (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        neck_cm REAL NOT NULL,
        waist_cm REAL NOT NULL,
        height_cm REAL NOT NULL,
        body_fat_pct REAL NOT NULL,
        logged_at INTEGER NOT NULL,
        note TEXT NOT NULL DEFAULT ''
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_body_fat_logs_time ON body_fat_logs(logged_at DESC)',
    );

    await db.execute('''
      CREATE TABLE IF NOT EXISTS med_items (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        dosage TEXT NOT NULL DEFAULT '',
        category TEXT NOT NULL DEFAULT 'supplement',
        cadence TEXT NOT NULL DEFAULT 'daily',
        reminder_enabled INTEGER NOT NULL DEFAULT 0,
        reminder_weekday INTEGER NOT NULL DEFAULT 7,
        reminder_hour INTEGER NOT NULL DEFAULT 8,
        reminder_minute INTEGER NOT NULL DEFAULT 0,
        note TEXT NOT NULL DEFAULT '',
        created_at INTEGER NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS med_logs (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        med_item_id INTEGER,
        med_name TEXT NOT NULL,
        dosage TEXT NOT NULL DEFAULT '',
        taken_at INTEGER NOT NULL,
        note TEXT NOT NULL DEFAULT '',
        FOREIGN KEY (med_item_id) REFERENCES med_items(id) ON DELETE SET NULL
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_med_logs_time ON med_logs(taken_at DESC)',
    );
  }

  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      await createV2Tables(db);
    }
  }

  Future<void> _onCreate(Database db, int version) async {
    await createSchema(db);
    await _seedStarterWorkouts(db);
  }

  Future<void> ensureSeededFoods() async {
    final db = await database;
    final count = Sqflite.firstIntValue(
      await db.rawQuery('SELECT COUNT(*) FROM foods'),
    );
    if ((count ?? 0) > 0) return;
    try {
      final raw = await rootBundle.loadString('assets/seed_foods.json');
      final List<dynamic> items = jsonDecode(raw) as List<dynamic>;
      final batch = db.batch();
      for (final item in items) {
        final map = item as Map<String, dynamic>;
        batch.insert('foods', {
          'name': map['name'],
          'brand': map['brand'] ?? '',
          'barcode': map['barcode'],
          'serving_size': (map['serving_size'] as num?)?.toDouble() ?? 100,
          'serving_unit': map['serving_unit'] ?? '1 serving',
          'calories': (map['calories'] as num?)?.toDouble() ?? 0,
          'protein': (map['protein'] as num?)?.toDouble() ?? 0,
          'carbs': (map['carbs'] as num?)?.toDouble() ?? 0,
          'fat': (map['fat'] as num?)?.toDouble() ?? 0,
          'source': 'seeded',
          'is_favorite': 0,
        });
      }
      await batch.commit(noResult: true);
    } catch (_) {
      // Asset may not be loaded in pure unit test environments.
    }
  }

  Future<void> _seedStarterWorkouts(Database db) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final w1 = await db.insert('workouts', {
      'name': 'Full Body Bodyweight HIIT',
      'prep_seconds': 10,
      'cooldown_seconds': 60,
      'rounds': 2,
      'rest_between_rounds_seconds': 45,
      'updated_at': now,
    });
    final exercises1 = [
      ('Jumping Jacks', 40, 15),
      ('Push-Ups', 40, 15),
      ('Bodyweight Squats', 40, 15),
      ('Mountain Climbers', 40, 15),
      ('Forearm Plank', 45, 15),
    ];
    for (int i = 0; i < exercises1.length; i++) {
      await db.insert('workout_exercises', {
        'workout_id': w1,
        'sort_order': i,
        'name': exercises1[i].$1,
        'work_seconds': exercises1[i].$2,
        'rest_seconds': exercises1[i].$3,
      });
    }

    final w2 = await db.insert('workouts', {
      'name': 'Quick Core & Mobility',
      'prep_seconds': 10,
      'cooldown_seconds': 45,
      'rounds': 2,
      'rest_between_rounds_seconds': 30,
      'updated_at': now,
    });
    final exercises2 = [
      ('Dead Bug', 35, 15),
      ('Bicycle Crunches', 35, 15),
      ('Glute Bridges', 40, 15),
      ('Bird-Dog Hold', 35, 15),
    ];
    for (int i = 0; i < exercises2.length; i++) {
      await db.insert('workout_exercises', {
        'workout_id': w2,
        'sort_order': i,
        'name': exercises2[i].$1,
        'work_seconds': exercises2[i].$2,
        'rest_seconds': exercises2[i].$3,
      });
    }
  }

  // ---- Settings ----
  Future<AppSettings> getSettings() async {
    final db = await database;
    final rows = await db.query('user_settings');
    final map = <String, String>{};
    for (final row in rows) {
      map[row['key'] as String] = row['value'] as String;
    }
    return AppSettings.fromKeyValueMap(map);
  }

  Future<void> saveSettings(AppSettings settings) async {
    final db = await database;
    final batch = db.batch();
    for (final entry in settings.toKeyValueMap().entries) {
      batch.insert(
        'user_settings',
        {'key': entry.key, 'value': entry.value},
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }
    await batch.commit(noResult: true);
  }

  // ---- Foods ----
  Future<List<FoodItem>> searchFoods(String query, {int limit = 60}) async {
    final db = await database;
    final q = query.trim();
    List<Map<String, Object?>> rows;
    if (q.isEmpty) {
      rows = await db.query(
        'foods',
        orderBy:
            'is_favorite DESC, COALESCE(last_used_at, 0) DESC, name COLLATE NOCASE ASC',
        limit: limit,
      );
    } else {
      rows = await db.query(
        'foods',
        where: 'name LIKE ? OR brand LIKE ? OR barcode = ?',
        whereArgs: ['%$q%', '%$q%', q],
        orderBy:
            'is_favorite DESC, COALESCE(last_used_at, 0) DESC, name COLLATE NOCASE ASC',
        limit: limit,
      );
    }
    return rows.map(FoodItem.fromMap).toList();
  }

  Future<FoodItem?> findFoodByBarcode(String barcode) async {
    final db = await database;
    final rows = await db.query(
      'foods',
      where: 'barcode = ?',
      whereArgs: [barcode],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return FoodItem.fromMap(rows.first);
  }

  Future<int> upsertFood(FoodItem item) async {
    final db = await database;
    if (item.id != null) {
      await db.update(
        'foods',
        item.toMap(),
        where: 'id = ?',
        whereArgs: [item.id],
      );
      return item.id!;
    }
    return db.insert('foods', item.toMap());
  }

  /// Saves an AI-estimated dish for future offline searches, deduplicating by
  /// name and keeping at most [maxAiFoods] AI-cached items (LRU eviction on
  /// non-favorites; past food_logs retain their own macro snapshots).
  Future<int> saveAiFoodOffline(
    FoodItem item, {
    int maxAiFoods = 100,
  }) async {
    final db = await database;
    final nowMs = (item.lastUsedAt ?? DateTime.now()).millisecondsSinceEpoch;
    final existing = await db.query(
      'foods',
      where: 'source = ? AND LOWER(name) = LOWER(?)',
      whereArgs: ['ai', item.name.trim()],
      limit: 1,
    );

    int savedId;
    if (existing.isNotEmpty) {
      savedId = existing.first['id'] as int;
      await db.update(
        'foods',
        {
          'name': item.name.trim(),
          'brand': item.brand,
          if (item.barcode != null) 'barcode': item.barcode,
          'serving_size': item.servingSize,
          'serving_unit': item.servingUnit,
          'calories': item.calories,
          'protein': item.protein,
          'carbs': item.carbs,
          'fat': item.fat,
          'last_used_at': nowMs,
        },
        where: 'id = ?',
        whereArgs: [savedId],
      );
    } else {
      savedId = await db.insert(
        'foods',
        item
            .copyWith(
              name: item.name.trim(),
              source: 'ai',
              lastUsedAt: DateTime.fromMillisecondsSinceEpoch(nowMs),
            )
            .toMap(),
      );
    }

    await enforceAiFoodLimit(maxAiFoods: maxAiFoods);
    return savedId;
  }

  Future<void> enforceAiFoodLimit({int maxAiFoods = 100}) async {
    final db = await database;
    final count = Sqflite.firstIntValue(
          await db.rawQuery("SELECT COUNT(*) FROM foods WHERE source = 'ai'"),
        ) ??
        0;
    if (count <= maxAiFoods) return;

    final excess = count - maxAiFoods;
    final toEvict = await db.query(
      'foods',
      columns: ['id'],
      where: 'source = ?',
      whereArgs: ['ai'],
      orderBy: 'is_favorite ASC, COALESCE(last_used_at, 0) ASC, id ASC',
      limit: excess,
    );
    if (toEvict.isEmpty) return;

    final batch = db.batch();
    for (final row in toEvict) {
      batch.delete('foods', where: 'id = ?', whereArgs: [row['id']]);
    }
    await batch.commit(noResult: true);
  }

  Future<void> toggleFavoriteFood(int id, bool isFavorite) async {
    final db = await database;
    await db.update(
      'foods',
      {'is_favorite': isFavorite ? 1 : 0},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<void> deleteFood(int id) async {
    final db = await database;
    await db.delete('foods', where: 'id = ?', whereArgs: [id]);
  }

  // ---- Food Logs ----
  Future<List<FoodLog>> getFoodLogsForDate(String date) async {
    final db = await database;
    final rows = await db.query(
      'food_logs',
      where: 'date = ?',
      whereArgs: [date],
      orderBy: 'logged_at ASC',
    );
    return rows.map(FoodLog.fromMap).toList();
  }

  Future<List<FoodLog>> getFoodLogsForDateRange(
    String startDate,
    String endDate,
  ) async {
    final db = await database;
    final rows = await db.query(
      'food_logs',
      where: 'date >= ? AND date <= ?',
      whereArgs: [startDate, endDate],
      orderBy: 'date ASC, logged_at ASC',
    );
    return rows.map(FoodLog.fromMap).toList();
  }

  Future<int> insertFoodLog(FoodLog log) async {
    final db = await database;
    final id = await db.insert('food_logs', log.toMap());
    if (log.foodId != null) {
      await db.update(
        'foods',
        {'last_used_at': DateTime.now().millisecondsSinceEpoch},
        where: 'id = ?',
        whereArgs: [log.foodId],
      );
    }
    return id;
  }

  Future<void> updateFoodLog(FoodLog log) async {
    if (log.id == null) return;
    final db = await database;
    await db.update(
      'food_logs',
      log.toMap(),
      where: 'id = ?',
      whereArgs: [log.id],
    );
  }

  Future<void> deleteFoodLog(int id) async {
    final db = await database;
    await db.delete('food_logs', where: 'id = ?', whereArgs: [id]);
  }

  // ---- Fasting ----
  Future<List<FastSession>> getFastSessions({int limit = 100}) async {
    final db = await database;
    final rows = await db.query(
      'fast_sessions',
      orderBy: 'start_time DESC',
      limit: limit,
    );
    return rows.map(FastSession.fromMap).toList();
  }

  Future<int> insertFastSession(FastSession session) async {
    final db = await database;
    return db.insert('fast_sessions', session.toMap());
  }

  Future<void> updateFastSession(FastSession session) async {
    if (session.id == null) return;
    final db = await database;
    await db.update(
      'fast_sessions',
      session.toMap(),
      where: 'id = ?',
      whereArgs: [session.id],
    );
  }

  Future<void> deleteFastSession(int id) async {
    final db = await database;
    await db.delete('fast_sessions', where: 'id = ?', whereArgs: [id]);
  }

  // ---- Workouts ----
  Future<List<WorkoutPlan>> getWorkouts() async {
    final db = await database;
    final workoutRows = await db.query('workouts', orderBy: 'updated_at DESC');
    final exerciseRows = await db.query(
      'workout_exercises',
      orderBy: 'workout_id ASC, sort_order ASC',
    );
    final byWorkout = <int, List<WorkoutExercise>>{};
    for (final row in exerciseRows) {
      final ex = WorkoutExercise.fromMap(row);
      byWorkout.putIfAbsent(ex.workoutId!, () => []).add(ex);
    }
    return workoutRows
        .map(
          (w) => WorkoutPlan.fromMap(
            w,
            exercises: byWorkout[w['id'] as int] ?? const [],
          ),
        )
        .toList();
  }

  Future<int> saveWorkoutPlan(WorkoutPlan plan) async {
    final db = await database;
    return db.transaction((txn) async {
      int workoutId;
      final workoutMap = plan.copyWith(updatedAt: DateTime.now()).toMap();
      if (plan.id != null) {
        workoutId = plan.id!;
        await txn.update(
          'workouts',
          workoutMap,
          where: 'id = ?',
          whereArgs: [workoutId],
        );
        await txn.delete(
          'workout_exercises',
          where: 'workout_id = ?',
          whereArgs: [workoutId],
        );
      } else {
        workoutId = await txn.insert('workouts', workoutMap);
      }
      for (int i = 0; i < plan.exercises.length; i++) {
        final ex = plan.exercises[i];
        await txn.insert('workout_exercises', {
          'workout_id': workoutId,
          'sort_order': i,
          'name': ex.name,
          'work_seconds': ex.workSeconds,
          'rest_seconds': ex.restSeconds,
        });
      }
      return workoutId;
    });
  }

  Future<void> deleteWorkoutPlan(int id) async {
    final db = await database;
    await db.delete('workouts', where: 'id = ?', whereArgs: [id]);
  }

  Future<List<WorkoutLog>> getWorkoutLogs({int limit = 50}) async {
    final db = await database;
    final rows = await db.query(
      'workout_logs',
      orderBy: 'completed_at DESC',
      limit: limit,
    );
    return rows.map(WorkoutLog.fromMap).toList();
  }

  Future<int> insertWorkoutLog(WorkoutLog log) async {
    final db = await database;
    return db.insert('workout_logs', log.toMap());
  }

  Future<void> deleteWorkoutLog(int id) async {
    final db = await database;
    await db.delete('workout_logs', where: 'id = ?', whereArgs: [id]);
  }

  // ---- Weight ----
  Future<List<WeightLog>> getWeightLogs({int limit = 365}) async {
    final db = await database;
    final rows = await db.query(
      'weight_logs',
      orderBy: 'logged_at DESC',
      limit: limit,
    );
    return rows.map(WeightLog.fromMap).toList();
  }

  Future<int> upsertWeightLog(WeightLog log) async {
    final db = await database;
    if (log.id != null) {
      await db.update(
        'weight_logs',
        log.toMap(),
        where: 'id = ?',
        whereArgs: [log.id],
      );
      return log.id!;
    }
    return db.insert('weight_logs', log.toMap());
  }

  Future<void> deleteWeightLog(int id) async {
    final db = await database;
    await db.delete('weight_logs', where: 'id = ?', whereArgs: [id]);
  }

  // ---- Body Fat (U.S. Navy) ----
  Future<List<BodyFatLog>> getBodyFatLogs({int limit = 200}) async {
    final db = await database;
    final rows = await db.query(
      'body_fat_logs',
      orderBy: 'logged_at DESC',
      limit: limit,
    );
    return rows.map(BodyFatLog.fromMap).toList();
  }

  Future<int> upsertBodyFatLog(BodyFatLog log) async {
    final db = await database;
    if (log.id != null) {
      await db.update(
        'body_fat_logs',
        log.toMap(),
        where: 'id = ?',
        whereArgs: [log.id],
      );
      return log.id!;
    }
    return db.insert('body_fat_logs', log.toMap());
  }

  Future<void> deleteBodyFatLog(int id) async {
    final db = await database;
    await db.delete('body_fat_logs', where: 'id = ?', whereArgs: [id]);
  }

  // ---- Medications & Supplements ----
  Future<List<MedItem>> getMedItems() async {
    final db = await database;
    final rows = await db.query(
      'med_items',
      orderBy: 'category ASC, name COLLATE NOCASE ASC',
    );
    return rows.map(MedItem.fromMap).toList();
  }

  Future<int> upsertMedItem(MedItem item) async {
    final db = await database;
    if (item.id != null) {
      await db.update(
        'med_items',
        item.toMap(),
        where: 'id = ?',
        whereArgs: [item.id],
      );
      return item.id!;
    }
    return db.insert('med_items', item.toMap());
  }

  Future<void> deleteMedItem(int id) async {
    final db = await database;
    await db.delete('med_items', where: 'id = ?', whereArgs: [id]);
  }

  Future<List<MedLog>> getMedLogs({int limit = 500}) async {
    final db = await database;
    final rows = await db.query(
      'med_logs',
      orderBy: 'taken_at DESC',
      limit: limit,
    );
    return rows.map(MedLog.fromMap).toList();
  }

  Future<int> upsertMedLog(MedLog log) async {
    final db = await database;
    if (log.id != null) {
      await db.update(
        'med_logs',
        log.toMap(),
        where: 'id = ?',
        whereArgs: [log.id],
      );
      return log.id!;
    }
    return db.insert('med_logs', log.toMap());
  }

  Future<void> deleteMedLog(int id) async {
    final db = await database;
    await db.delete('med_logs', where: 'id = ?', whereArgs: [id]);
  }

  // ---- Backup & Restore (Full Raw Data Snapshot) ----
  Future<Map<String, dynamic>> exportFullSnapshot() async {
    final db = await database;
    return {
      'app': 'Big Boy',
      'schema_version': schemaVersion,
      'exported_at': DateTime.now().toUtc().toIso8601String(),
      'tables': {
        'user_settings': await db.query('user_settings'),
        'foods': await db.query('foods'),
        'food_logs': await db.query('food_logs'),
        'fast_sessions': await db.query('fast_sessions'),
        'workouts': await db.query('workouts'),
        'workout_exercises': await db.query('workout_exercises'),
        'workout_logs': await db.query('workout_logs'),
        'weight_logs': await db.query('weight_logs'),
        'body_fat_logs': await db.query('body_fat_logs'),
        'med_items': await db.query('med_items'),
        'med_logs': await db.query('med_logs'),
      },
    };
  }

  Future<void> restoreFullSnapshot(Map<String, dynamic> snapshot) async {
    final tables = snapshot['tables'];
    if (tables is! Map<String, dynamic>) {
      throw const FormatException('Invalid backup file: missing tables.');
    }
    final db = await database;
    await db.transaction((txn) async {
      // Clear in dependency-safe order
      await txn.delete('food_logs');
      await txn.delete('foods');
      await txn.delete('fast_sessions');
      await txn.delete('workout_logs');
      await txn.delete('workout_exercises');
      await txn.delete('workouts');
      await txn.delete('weight_logs');
      await txn.delete('body_fat_logs');
      await txn.delete('med_logs');
      await txn.delete('med_items');
      await txn.delete('user_settings');

      Future<void> insertRows(String table) async {
        final rows = tables[table];
        if (rows is! List) return;
        for (final row in rows) {
          if (row is Map) {
            await txn.insert(
              table,
              Map<String, Object?>.from(row),
              conflictAlgorithm: ConflictAlgorithm.replace,
            );
          }
        }
      }

      await insertRows('user_settings');
      await insertRows('foods');
      await insertRows('food_logs');
      await insertRows('fast_sessions');
      await insertRows('workouts');
      await insertRows('workout_exercises');
      await insertRows('workout_logs');
      await insertRows('weight_logs');
      await insertRows('body_fat_logs');
      await insertRows('med_items');
      await insertRows('med_logs');
    });
  }

  Future<void> close() async {
    await _db?.close();
    _db = null;
  }
}
