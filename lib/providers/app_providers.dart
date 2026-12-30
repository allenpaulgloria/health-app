import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/utils/formatters.dart';
import '../data/db/app_database.dart';
import '../data/models/models.dart';
import '../services/backup_service.dart';
import '../services/gemini_nutrition_service.dart';
import '../services/open_food_facts_service.dart';
import '../services/weigh_in_reminder_service.dart';

final databaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase();
  ref.onDispose(db.close);
  return db;
});

final openFoodFactsProvider = Provider<OpenFoodFactsService>(
  (ref) => OpenFoodFactsService(),
);

final geminiNutritionProvider = Provider<GeminiNutritionService>(
  (ref) => GeminiNutritionService(),
);

final backupServiceProvider = Provider<BackupService>(
  (ref) => BackupService(ref.watch(databaseProvider)),
);

final weighInReminderServiceProvider = Provider<WeighInReminderService>(
  (ref) => WeighInReminderService(),
);

final selectedTabProvider = StateProvider<int>((ref) => 0);

final selectedFoodDateProvider = StateProvider<DateTime>((ref) {
  final now = DateTime.now();
  return DateTime(now.year, now.month, now.day);
});

// ---- Settings ----
final settingsProvider =
    AsyncNotifierProvider<SettingsNotifier, AppSettings>(SettingsNotifier.new);

class SettingsNotifier extends AsyncNotifier<AppSettings> {
  @override
  Future<AppSettings> build() async {
    final db = ref.watch(databaseProvider);
    await db.ensureSeededFoods();
    return db.getSettings();
  }

  Future<void> updateSettings(AppSettings next) async {
    final db = ref.read(databaseProvider);
    await db.saveSettings(next);
    state = AsyncData(next);
  }
}

// ---- Food Logs ----
final foodLogsProvider =
    AsyncNotifierProvider<FoodLogsNotifier, List<FoodLog>>(FoodLogsNotifier.new);

class FoodLogsNotifier extends AsyncNotifier<List<FoodLog>> {
  @override
  Future<List<FoodLog>> build() async {
    final db = ref.watch(databaseProvider);
    final date = ref.watch(selectedFoodDateProvider);
    return db.getFoodLogsForDate(VitalFormatters.dateKey(date));
  }

  Future<void> addLog(FoodLog log) async {
    final db = ref.read(databaseProvider);
    await db.insertFoodLog(log);
    ref.invalidateSelf();
    ref.invalidate(todayFoodLogsProvider);
    ref.invalidate(weeklyFoodLogsProvider);
  }

  Future<void> addMultipleLogs(List<FoodLog> logs) async {
    final db = ref.read(databaseProvider);
    for (final log in logs) {
      await db.insertFoodLog(log);
    }
    ref.invalidateSelf();
    ref.invalidate(todayFoodLogsProvider);
    ref.invalidate(weeklyFoodLogsProvider);
  }

  Future<void> updateLog(FoodLog log) async {
    final db = ref.read(databaseProvider);
    await db.updateFoodLog(log);
    ref.invalidateSelf();
    ref.invalidate(todayFoodLogsProvider);
    ref.invalidate(weeklyFoodLogsProvider);
  }

  Future<void> deleteLog(int id) async {
    final db = ref.read(databaseProvider);
    await db.deleteFoodLog(id);
    ref.invalidateSelf();
    ref.invalidate(todayFoodLogsProvider);
    ref.invalidate(weeklyFoodLogsProvider);
  }
}

final todayFoodLogsProvider = FutureProvider<List<FoodLog>>((ref) async {
  final db = ref.watch(databaseProvider);
  return db.getFoodLogsForDate(VitalFormatters.dateKey(DateTime.now()));
});

/// Previous 7 completed calendar days (Yesterday back 7 days, excluding Today).
final weeklyFoodLogsProvider = FutureProvider<List<FoodLog>>((ref) async {
  final db = ref.watch(databaseProvider);
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final start = VitalFormatters.dateKey(today.subtract(const Duration(days: 7)));
  final end = VitalFormatters.dateKey(today.subtract(const Duration(days: 1)));
  return db.getFoodLogsForDateRange(start, end);
});

// ---- Fasting ----
final fastSessionsProvider =
    AsyncNotifierProvider<FastSessionsNotifier, List<FastSession>>(
  FastSessionsNotifier.new,
);

class FastSessionsNotifier extends AsyncNotifier<List<FastSession>> {
  @override
  Future<List<FastSession>> build() async {
    final db = ref.watch(databaseProvider);
    return db.getFastSessions();
  }

  Future<void> startFast({
    required double targetHours,
    DateTime? startTime,
    String note = '',
  }) async {
    final db = ref.read(databaseProvider);
    final existing = state.valueOrNull ?? await db.getFastSessions();
    final active = existing.where((s) => s.isActive).toList();
    final now = startTime ?? DateTime.now();
    // End any previously active fast cleanly before starting a new one
    for (final s in active) {
      await db.updateFastSession(s.copyWith(endTime: now));
    }
    await db.insertFastSession(
      FastSession(startTime: now, targetHours: targetHours, note: note),
    );
    ref.invalidateSelf();
  }

  Future<void> endActiveFast({DateTime? endTime}) async {
    final db = ref.read(databaseProvider);
    final existing = state.valueOrNull ?? await db.getFastSessions();
    final active = existing.where((s) => s.isActive).firstOrNull;
    if (active == null) return;
    await db.updateFastSession(active.copyWith(endTime: endTime ?? DateTime.now()));
    ref.invalidateSelf();
  }

  Future<void> updateSession(FastSession session) async {
    final db = ref.read(databaseProvider);
    await db.updateFastSession(session);
    ref.invalidateSelf();
  }

  Future<void> deleteSession(int id) async {
    final db = ref.read(databaseProvider);
    await db.deleteFastSession(id);
    ref.invalidateSelf();
  }
}

final activeFastProvider = Provider<FastSession?>((ref) {
  final sessions = ref.watch(fastSessionsProvider).valueOrNull ?? const [];
  return sessions.where((s) => s.isActive).firstOrNull;
});

// ---- Workouts ----
final workoutsProvider =
    AsyncNotifierProvider<WorkoutsNotifier, List<WorkoutPlan>>(
  WorkoutsNotifier.new,
);

class WorkoutsNotifier extends AsyncNotifier<List<WorkoutPlan>> {
  @override
  Future<List<WorkoutPlan>> build() async {
    final db = ref.watch(databaseProvider);
    return db.getWorkouts();
  }

  Future<int> savePlan(WorkoutPlan plan) async {
    final db = ref.read(databaseProvider);
    final id = await db.saveWorkoutPlan(plan);
    ref.invalidateSelf();
    return id;
  }

  Future<void> duplicatePlan(WorkoutPlan plan) async {
    final copy = WorkoutPlan(
      name: '${plan.name} (Copy)',
      prepSeconds: plan.prepSeconds,
      cooldownSeconds: plan.cooldownSeconds,
      rounds: plan.rounds,
      restBetweenRoundsSeconds: plan.restBetweenRoundsSeconds,
      updatedAt: DateTime.now(),
      exercises: plan.exercises
          .map(
            (e) => WorkoutExercise(
              sortOrder: e.sortOrder,
              name: e.name,
              workSeconds: e.workSeconds,
              restSeconds: e.restSeconds,
            ),
          )
          .toList(),
    );
    await savePlan(copy);
  }

  Future<void> deletePlan(int id) async {
    final db = ref.read(databaseProvider);
    await db.deleteWorkoutPlan(id);
    ref.invalidateSelf();
  }
}

final workoutLogsProvider =
    AsyncNotifierProvider<WorkoutLogsNotifier, List<WorkoutLog>>(
  WorkoutLogsNotifier.new,
);

class WorkoutLogsNotifier extends AsyncNotifier<List<WorkoutLog>> {
  @override
  Future<List<WorkoutLog>> build() async {
    final db = ref.watch(databaseProvider);
    return db.getWorkoutLogs();
  }

  Future<void> addLog(WorkoutLog log) async {
    final db = ref.read(databaseProvider);
    await db.insertWorkoutLog(log);
    ref.invalidateSelf();
  }

  Future<void> deleteLog(int id) async {
    final db = ref.read(databaseProvider);
    await db.deleteWorkoutLog(id);
    ref.invalidateSelf();
  }
}

// ---- Weight ----
final weightLogsProvider =
    AsyncNotifierProvider<WeightLogsNotifier, List<WeightLog>>(
  WeightLogsNotifier.new,
);

class WeightLogsNotifier extends AsyncNotifier<List<WeightLog>> {
  @override
  Future<List<WeightLog>> build() async {
    final db = ref.watch(databaseProvider);
    return db.getWeightLogs();
  }

  Future<void> saveLog(WeightLog log) async {
    final db = ref.read(databaseProvider);
    await db.upsertWeightLog(log);
    ref.invalidateSelf();
  }

  Future<void> deleteLog(int id) async {
    final db = ref.read(databaseProvider);
    await db.deleteWeightLog(id);
    ref.invalidateSelf();
  }
}

void invalidateAllAppProviders(WidgetRef ref) {
  ref.invalidate(settingsProvider);
  ref.invalidate(foodLogsProvider);
  ref.invalidate(todayFoodLogsProvider);
  ref.invalidate(weeklyFoodLogsProvider);
  ref.invalidate(fastSessionsProvider);
  ref.invalidate(workoutsProvider);
  ref.invalidate(workoutLogsProvider);
  ref.invalidate(weightLogsProvider);
}
