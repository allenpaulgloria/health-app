import 'package:flutter/material.dart';

enum WeightUnit { kg, lbs }

enum MealType {
  breakfast('Breakfast'),
  lunch('Lunch'),
  dinner('Dinner'),
  snack('Snack');

  const MealType(this.label);
  final String label;

  static MealType fromKey(String key) {
    return MealType.values.firstWhere(
      (e) => e.name == key,
      orElse: () => MealType.snack,
    );
  }
}

class AppSettings {
  final int dailyCalories;
  final double dailyProtein;
  final double dailyCarbs;
  final double dailyFat;
  final WeightUnit weightUnit;
  final double? goalWeightKg;
  final double targetWeeklyLossKg;
  final DateTime? weightPaceStartDate;
  final ThemeMode themeMode;
  final double defaultFastHours;
  final bool soundCuesEnabled;
  final bool ttsEnabled;
  final String ttsLocale;
  final String geminiModel;
  final bool autoBackupWifi;
  final DateTime? lastBackupAt;
  final bool weighInReminderEnabled;
  final int weighInReminderWeekday; // 1 = Mon ... 7 = Sun
  final int weighInReminderHour;
  final int weighInReminderMinute;

  const AppSettings({
    this.dailyCalories = 2000,
    this.dailyProtein = 140,
    this.dailyCarbs = 200,
    this.dailyFat = 65,
    this.weightUnit = WeightUnit.kg,
    this.goalWeightKg,
    this.targetWeeklyLossKg = 1.0,
    this.weightPaceStartDate,
    this.themeMode = ThemeMode.system,
    this.defaultFastHours = 16,
    this.soundCuesEnabled = true,
    this.ttsEnabled = true,
    this.ttsLocale = 'en-IN',
    this.geminiModel = 'gemini-helium',
    this.autoBackupWifi = false,
    this.lastBackupAt,
    this.weighInReminderEnabled = false,
    this.weighInReminderWeekday = DateTime.sunday,
    this.weighInReminderHour = 8,
    this.weighInReminderMinute = 0,
  });

  AppSettings copyWith({
    int? dailyCalories,
    double? dailyProtein,
    double? dailyCarbs,
    double? dailyFat,
    WeightUnit? weightUnit,
    double? goalWeightKg,
    bool clearGoalWeight = false,
    double? targetWeeklyLossKg,
    DateTime? weightPaceStartDate,
    bool clearWeightPaceStartDate = false,
    ThemeMode? themeMode,
    double? defaultFastHours,
    bool? soundCuesEnabled,
    bool? ttsEnabled,
    String? ttsLocale,
    String? geminiModel,
    bool? autoBackupWifi,
    DateTime? lastBackupAt,
    bool clearLastBackup = false,
    bool? weighInReminderEnabled,
    int? weighInReminderWeekday,
    int? weighInReminderHour,
    int? weighInReminderMinute,
  }) {
    return AppSettings(
      dailyCalories: dailyCalories ?? this.dailyCalories,
      dailyProtein: dailyProtein ?? this.dailyProtein,
      dailyCarbs: dailyCarbs ?? this.dailyCarbs,
      dailyFat: dailyFat ?? this.dailyFat,
      weightUnit: weightUnit ?? this.weightUnit,
      goalWeightKg: clearGoalWeight ? null : (goalWeightKg ?? this.goalWeightKg),
      targetWeeklyLossKg: targetWeeklyLossKg ?? this.targetWeeklyLossKg,
      weightPaceStartDate: clearWeightPaceStartDate
          ? null
          : (weightPaceStartDate ?? this.weightPaceStartDate),
      themeMode: themeMode ?? this.themeMode,
      defaultFastHours: defaultFastHours ?? this.defaultFastHours,
      soundCuesEnabled: soundCuesEnabled ?? this.soundCuesEnabled,
      ttsEnabled: ttsEnabled ?? this.ttsEnabled,
      ttsLocale: ttsLocale ?? this.ttsLocale,
      geminiModel: geminiModel ?? this.geminiModel,
      autoBackupWifi: autoBackupWifi ?? this.autoBackupWifi,
      lastBackupAt: clearLastBackup ? null : (lastBackupAt ?? this.lastBackupAt),
      weighInReminderEnabled:
          weighInReminderEnabled ?? this.weighInReminderEnabled,
      weighInReminderWeekday:
          weighInReminderWeekday ?? this.weighInReminderWeekday,
      weighInReminderHour: weighInReminderHour ?? this.weighInReminderHour,
      weighInReminderMinute:
          weighInReminderMinute ?? this.weighInReminderMinute,
    );
  }

  Map<String, String> toKeyValueMap() => {
        'daily_calories': dailyCalories.toString(),
        'daily_protein': dailyProtein.toString(),
        'daily_carbs': dailyCarbs.toString(),
        'daily_fat': dailyFat.toString(),
        'weight_unit': weightUnit.name,
        'goal_weight_kg': goalWeightKg?.toString() ?? '',
        'target_weekly_loss_kg': targetWeeklyLossKg.toString(),
        'weight_pace_start_date': weightPaceStartDate?.toIso8601String() ?? '',
        'theme_mode': themeMode.name,
        'default_fast_hours': defaultFastHours.toString(),
        'sound_cues_enabled': soundCuesEnabled ? '1' : '0',
        'tts_enabled': ttsEnabled ? '1' : '0',
        'tts_locale': ttsLocale,
        'gemini_model': geminiModel,
        'auto_backup_wifi': autoBackupWifi ? '1' : '0',
        'last_backup_at': lastBackupAt?.toIso8601String() ?? '',
        'weigh_in_reminder_enabled': weighInReminderEnabled ? '1' : '0',
        'weigh_in_reminder_weekday': weighInReminderWeekday.toString(),
        'weigh_in_reminder_hour': weighInReminderHour.toString(),
        'weigh_in_reminder_minute': weighInReminderMinute.toString(),
      };

  static AppSettings fromKeyValueMap(Map<String, String> map) {
    ThemeMode parseTheme(String? v) {
      switch (v) {
        case 'light':
          return ThemeMode.light;
        case 'dark':
          return ThemeMode.dark;
        default:
          return ThemeMode.system;
      }
    }

    final goalRaw = map['goal_weight_kg'];
    final lastBackupRaw = map['last_backup_at'];
    final paceStartRaw = map['weight_pace_start_date'];
    return AppSettings(
      dailyCalories: int.tryParse(map['daily_calories'] ?? '') ?? 2000,
      dailyProtein: double.tryParse(map['daily_protein'] ?? '') ?? 140,
      dailyCarbs: double.tryParse(map['daily_carbs'] ?? '') ?? 200,
      dailyFat: double.tryParse(map['daily_fat'] ?? '') ?? 65,
      weightUnit: map['weight_unit'] == 'lbs' ? WeightUnit.lbs : WeightUnit.kg,
      goalWeightKg:
          (goalRaw != null && goalRaw.isNotEmpty) ? double.tryParse(goalRaw) : null,
      targetWeeklyLossKg:
          double.tryParse(map['target_weekly_loss_kg'] ?? '') ?? 1.0,
      weightPaceStartDate: (paceStartRaw != null && paceStartRaw.isNotEmpty)
          ? DateTime.tryParse(paceStartRaw)
          : null,
      themeMode: parseTheme(map['theme_mode']),
      defaultFastHours: double.tryParse(map['default_fast_hours'] ?? '') ?? 16,
      soundCuesEnabled: (map['sound_cues_enabled'] ?? '1') != '0',
      ttsEnabled: (map['tts_enabled'] ?? '1') != '0',
      ttsLocale: (map['tts_locale']?.isNotEmpty ?? false)
          ? map['tts_locale']!
          : 'en-IN',
      geminiModel: (map['gemini_model']?.isNotEmpty ?? false)
          ? map['gemini_model']!
          : 'gemini-helium',
      autoBackupWifi: map['auto_backup_wifi'] == '1',
      lastBackupAt: (lastBackupRaw != null && lastBackupRaw.isNotEmpty)
          ? DateTime.tryParse(lastBackupRaw)
          : null,
      weighInReminderEnabled: map['weigh_in_reminder_enabled'] == '1',
      weighInReminderWeekday:
          (int.tryParse(map['weigh_in_reminder_weekday'] ?? '') ??
                  DateTime.sunday)
              .clamp(1, 7),
      weighInReminderHour:
          (int.tryParse(map['weigh_in_reminder_hour'] ?? '') ?? 8).clamp(0, 23),
      weighInReminderMinute:
          (int.tryParse(map['weigh_in_reminder_minute'] ?? '') ?? 0)
              .clamp(0, 59),
    );
  }
}

class FoodItem {
  final int? id;
  final String name;
  final String brand;
  final String? barcode;
  final double servingSize;
  final String servingUnit;
  final double calories;
  final double protein;
  final double carbs;
  final double fat;
  final String source; // seeded | custom | ai | openfoodfacts
  final bool isFavorite;
  final DateTime? lastUsedAt;

  const FoodItem({
    this.id,
    required this.name,
    this.brand = '',
    this.barcode,
    this.servingSize = 100,
    this.servingUnit = '1 serving',
    required this.calories,
    required this.protein,
    required this.carbs,
    required this.fat,
    this.source = 'custom',
    this.isFavorite = false,
    this.lastUsedAt,
  });

  FoodItem copyWith({
    int? id,
    String? name,
    String? brand,
    String? barcode,
    double? servingSize,
    String? servingUnit,
    double? calories,
    double? protein,
    double? carbs,
    double? fat,
    String? source,
    bool? isFavorite,
    DateTime? lastUsedAt,
  }) {
    return FoodItem(
      id: id ?? this.id,
      name: name ?? this.name,
      brand: brand ?? this.brand,
      barcode: barcode ?? this.barcode,
      servingSize: servingSize ?? this.servingSize,
      servingUnit: servingUnit ?? this.servingUnit,
      calories: calories ?? this.calories,
      protein: protein ?? this.protein,
      carbs: carbs ?? this.carbs,
      fat: fat ?? this.fat,
      source: source ?? this.source,
      isFavorite: isFavorite ?? this.isFavorite,
      lastUsedAt: lastUsedAt ?? this.lastUsedAt,
    );
  }

  Map<String, Object?> toMap() => {
        if (id != null) 'id': id,
        'name': name,
        'brand': brand,
        'barcode': barcode,
        'serving_size': servingSize,
        'serving_unit': servingUnit,
        'calories': calories,
        'protein': protein,
        'carbs': carbs,
        'fat': fat,
        'source': source,
        'is_favorite': isFavorite ? 1 : 0,
        'last_used_at': lastUsedAt?.millisecondsSinceEpoch,
      };

  static FoodItem fromMap(Map<String, Object?> map) {
    final lastUsed = map['last_used_at'] as int?;
    return FoodItem(
      id: map['id'] as int?,
      name: (map['name'] as String?) ?? '',
      brand: (map['brand'] as String?) ?? '',
      barcode: map['barcode'] as String?,
      servingSize: (map['serving_size'] as num?)?.toDouble() ?? 100,
      servingUnit: (map['serving_unit'] as String?) ?? '1 serving',
      calories: (map['calories'] as num?)?.toDouble() ?? 0,
      protein: (map['protein'] as num?)?.toDouble() ?? 0,
      carbs: (map['carbs'] as num?)?.toDouble() ?? 0,
      fat: (map['fat'] as num?)?.toDouble() ?? 0,
      source: (map['source'] as String?) ?? 'custom',
      isFavorite: (map['is_favorite'] as int?) == 1,
      lastUsedAt: lastUsed != null
          ? DateTime.fromMillisecondsSinceEpoch(lastUsed)
          : null,
    );
  }
}

class FoodLog {
  final int? id;
  final String date; // YYYY-MM-DD
  final MealType mealType;
  final int? foodId;
  final String foodName;
  final String servingUnit;
  final double servings;
  final double calories;
  final double protein;
  final double carbs;
  final double fat;
  final DateTime loggedAt;

  const FoodLog({
    this.id,
    required this.date,
    required this.mealType,
    this.foodId,
    required this.foodName,
    this.servingUnit = '1 serving',
    this.servings = 1.0,
    required this.calories,
    required this.protein,
    required this.carbs,
    required this.fat,
    required this.loggedAt,
  });

  FoodLog copyWith({
    int? id,
    String? date,
    MealType? mealType,
    int? foodId,
    String? foodName,
    String? servingUnit,
    double? servings,
    double? calories,
    double? protein,
    double? carbs,
    double? fat,
    DateTime? loggedAt,
  }) {
    return FoodLog(
      id: id ?? this.id,
      date: date ?? this.date,
      mealType: mealType ?? this.mealType,
      foodId: foodId ?? this.foodId,
      foodName: foodName ?? this.foodName,
      servingUnit: servingUnit ?? this.servingUnit,
      servings: servings ?? this.servings,
      calories: calories ?? this.calories,
      protein: protein ?? this.protein,
      carbs: carbs ?? this.carbs,
      fat: fat ?? this.fat,
      loggedAt: loggedAt ?? this.loggedAt,
    );
  }

  Map<String, Object?> toMap() => {
        if (id != null) 'id': id,
        'date': date,
        'meal_type': mealType.name,
        'food_id': foodId,
        'food_name': foodName,
        'serving_unit': servingUnit,
        'servings': servings,
        'calories': calories,
        'protein': protein,
        'carbs': carbs,
        'fat': fat,
        'logged_at': loggedAt.millisecondsSinceEpoch,
      };

  static FoodLog fromMap(Map<String, Object?> map) {
    return FoodLog(
      id: map['id'] as int?,
      date: (map['date'] as String?) ?? '',
      mealType: MealType.fromKey((map['meal_type'] as String?) ?? 'snack'),
      foodId: map['food_id'] as int?,
      foodName: (map['food_name'] as String?) ?? '',
      servingUnit: (map['serving_unit'] as String?) ?? '1 serving',
      servings: (map['servings'] as num?)?.toDouble() ?? 1.0,
      calories: (map['calories'] as num?)?.toDouble() ?? 0,
      protein: (map['protein'] as num?)?.toDouble() ?? 0,
      carbs: (map['carbs'] as num?)?.toDouble() ?? 0,
      fat: (map['fat'] as num?)?.toDouble() ?? 0,
      loggedAt: DateTime.fromMillisecondsSinceEpoch(
        (map['logged_at'] as int?) ?? DateTime.now().millisecondsSinceEpoch,
      ),
    );
  }
}

class MacroTotals {
  final double calories;
  final double protein;
  final double carbs;
  final double fat;

  const MacroTotals({
    this.calories = 0,
    this.protein = 0,
    this.carbs = 0,
    this.fat = 0,
  });

  static MacroTotals fromLogs(Iterable<FoodLog> logs) {
    double cals = 0, p = 0, c = 0, f = 0;
    for (final log in logs) {
      cals += log.calories;
      p += log.protein;
      c += log.carbs;
      f += log.fat;
    }
    return MacroTotals(calories: cals, protein: p, carbs: c, fat: f);
  }
}

class FastSession {
  final int? id;
  final DateTime startTime;
  final DateTime? endTime;
  final double targetHours;
  final String note;

  const FastSession({
    this.id,
    required this.startTime,
    this.endTime,
    required this.targetHours,
    this.note = '',
  });

  bool get isActive => endTime == null;

  Duration elapsedAt(DateTime now) {
    final end = endTime ?? now;
    final diff = end.difference(startTime);
    return diff.isNegative ? Duration.zero : diff;
  }

  Duration get targetDuration => Duration(minutes: (targetHours * 60).round());

  DateTime get targetEndTime => startTime.add(targetDuration);

  double progressAt(DateTime now) {
    final targetSec = targetDuration.inSeconds;
    if (targetSec <= 0) return 1.0;
    return (elapsedAt(now).inSeconds / targetSec).clamp(0.0, 1.0);
  }

  bool reachedGoalAt(DateTime now) => elapsedAt(now) >= targetDuration;

  FastSession copyWith({
    int? id,
    DateTime? startTime,
    DateTime? endTime,
    bool clearEndTime = false,
    double? targetHours,
    String? note,
  }) {
    return FastSession(
      id: id ?? this.id,
      startTime: startTime ?? this.startTime,
      endTime: clearEndTime ? null : (endTime ?? this.endTime),
      targetHours: targetHours ?? this.targetHours,
      note: note ?? this.note,
    );
  }

  Map<String, Object?> toMap() => {
        if (id != null) 'id': id,
        'start_time': startTime.millisecondsSinceEpoch,
        'end_time': endTime?.millisecondsSinceEpoch,
        'target_hours': targetHours,
        'note': note,
      };

  static FastSession fromMap(Map<String, Object?> map) {
    final endMs = map['end_time'] as int?;
    return FastSession(
      id: map['id'] as int?,
      startTime: DateTime.fromMillisecondsSinceEpoch(map['start_time'] as int),
      endTime: endMs != null ? DateTime.fromMillisecondsSinceEpoch(endMs) : null,
      targetHours: (map['target_hours'] as num?)?.toDouble() ?? 16,
      note: (map['note'] as String?) ?? '',
    );
  }
}

class WorkoutExercise {
  final int? id;
  final int? workoutId;
  final int sortOrder;
  final String name;
  final int workSeconds;
  final int restSeconds;

  const WorkoutExercise({
    this.id,
    this.workoutId,
    required this.sortOrder,
    required this.name,
    required this.workSeconds,
    this.restSeconds = 15,
  });

  WorkoutExercise copyWith({
    int? id,
    int? workoutId,
    int? sortOrder,
    String? name,
    int? workSeconds,
    int? restSeconds,
  }) {
    return WorkoutExercise(
      id: id ?? this.id,
      workoutId: workoutId ?? this.workoutId,
      sortOrder: sortOrder ?? this.sortOrder,
      name: name ?? this.name,
      workSeconds: workSeconds ?? this.workSeconds,
      restSeconds: restSeconds ?? this.restSeconds,
    );
  }

  Map<String, Object?> toMap() => {
        if (id != null) 'id': id,
        'workout_id': workoutId,
        'sort_order': sortOrder,
        'name': name,
        'work_seconds': workSeconds,
        'rest_seconds': restSeconds,
      };

  static WorkoutExercise fromMap(Map<String, Object?> map) {
    return WorkoutExercise(
      id: map['id'] as int?,
      workoutId: map['workout_id'] as int?,
      sortOrder: (map['sort_order'] as int?) ?? 0,
      name: (map['name'] as String?) ?? '',
      workSeconds: (map['work_seconds'] as int?) ?? 30,
      restSeconds: (map['rest_seconds'] as int?) ?? 15,
    );
  }
}

class WorkoutPlan {
  final int? id;
  final String name;
  final int prepSeconds;
  final int cooldownSeconds;
  final int rounds;
  final int restBetweenRoundsSeconds;
  final DateTime updatedAt;
  final List<WorkoutExercise> exercises;

  const WorkoutPlan({
    this.id,
    required this.name,
    this.prepSeconds = 10,
    this.cooldownSeconds = 60,
    this.rounds = 1,
    this.restBetweenRoundsSeconds = 45,
    required this.updatedAt,
    this.exercises = const [],
  });

  int get totalDurationSeconds {
    if (exercises.isEmpty) return prepSeconds + cooldownSeconds;
    int total = prepSeconds;
    for (int r = 0; r < rounds; r++) {
      for (int i = 0; i < exercises.length; i++) {
        final ex = exercises[i];
        total += ex.workSeconds;
        final isLastExerciseInRound = i == exercises.length - 1;
        if (!isLastExerciseInRound) {
          total += ex.restSeconds;
        }
      }
      if (r < rounds - 1) {
        total += restBetweenRoundsSeconds;
      }
    }
    total += cooldownSeconds;
    return total;
  }

  WorkoutPlan copyWith({
    int? id,
    String? name,
    int? prepSeconds,
    int? cooldownSeconds,
    int? rounds,
    int? restBetweenRoundsSeconds,
    DateTime? updatedAt,
    List<WorkoutExercise>? exercises,
  }) {
    return WorkoutPlan(
      id: id ?? this.id,
      name: name ?? this.name,
      prepSeconds: prepSeconds ?? this.prepSeconds,
      cooldownSeconds: cooldownSeconds ?? this.cooldownSeconds,
      rounds: rounds ?? this.rounds,
      restBetweenRoundsSeconds:
          restBetweenRoundsSeconds ?? this.restBetweenRoundsSeconds,
      updatedAt: updatedAt ?? this.updatedAt,
      exercises: exercises ?? this.exercises,
    );
  }

  Map<String, Object?> toMap() => {
        if (id != null) 'id': id,
        'name': name,
        'prep_seconds': prepSeconds,
        'cooldown_seconds': cooldownSeconds,
        'rounds': rounds,
        'rest_between_rounds_seconds': restBetweenRoundsSeconds,
        'updated_at': updatedAt.millisecondsSinceEpoch,
      };

  static WorkoutPlan fromMap(
    Map<String, Object?> map, {
    List<WorkoutExercise> exercises = const [],
  }) {
    return WorkoutPlan(
      id: map['id'] as int?,
      name: (map['name'] as String?) ?? '',
      prepSeconds: (map['prep_seconds'] as int?) ?? 10,
      cooldownSeconds: (map['cooldown_seconds'] as int?) ?? 60,
      rounds: (map['rounds'] as int?) ?? 1,
      restBetweenRoundsSeconds:
          (map['rest_between_rounds_seconds'] as int?) ?? 45,
      updatedAt: DateTime.fromMillisecondsSinceEpoch(
        (map['updated_at'] as int?) ?? DateTime.now().millisecondsSinceEpoch,
      ),
      exercises: exercises,
    );
  }
}

class WorkoutLog {
  final int? id;
  final int? workoutId;
  final String workoutName;
  final DateTime completedAt;
  final int totalDurationSeconds;

  const WorkoutLog({
    this.id,
    this.workoutId,
    required this.workoutName,
    required this.completedAt,
    required this.totalDurationSeconds,
  });

  Map<String, Object?> toMap() => {
        if (id != null) 'id': id,
        'workout_id': workoutId,
        'workout_name': workoutName,
        'completed_at': completedAt.millisecondsSinceEpoch,
        'total_duration_seconds': totalDurationSeconds,
      };

  static WorkoutLog fromMap(Map<String, Object?> map) {
    return WorkoutLog(
      id: map['id'] as int?,
      workoutId: map['workout_id'] as int?,
      workoutName: (map['workout_name'] as String?) ?? '',
      completedAt: DateTime.fromMillisecondsSinceEpoch(
        (map['completed_at'] as int?) ?? DateTime.now().millisecondsSinceEpoch,
      ),
      totalDurationSeconds: (map['total_duration_seconds'] as int?) ?? 0,
    );
  }
}

class WeightLog {
  final int? id;
  final double weightKg;
  final DateTime loggedAt;
  final String note;

  const WeightLog({
    this.id,
    required this.weightKg,
    required this.loggedAt,
    this.note = '',
  });

  double displayWeight(WeightUnit unit) {
    return unit == WeightUnit.lbs ? weightKg * 2.2046226218 : weightKg;
  }

  static double toKg(double value, WeightUnit unit) {
    return unit == WeightUnit.lbs ? value / 2.2046226218 : value;
  }

  WeightLog copyWith({
    int? id,
    double? weightKg,
    DateTime? loggedAt,
    String? note,
  }) {
    return WeightLog(
      id: id ?? this.id,
      weightKg: weightKg ?? this.weightKg,
      loggedAt: loggedAt ?? this.loggedAt,
      note: note ?? this.note,
    );
  }

  Map<String, Object?> toMap() => {
        if (id != null) 'id': id,
        'weight_kg': weightKg,
        'logged_at': loggedAt.millisecondsSinceEpoch,
        'note': note,
      };

  static WeightLog fromMap(Map<String, Object?> map) {
    return WeightLog(
      id: map['id'] as int?,
      weightKg: (map['weight_kg'] as num).toDouble(),
      loggedAt: DateTime.fromMillisecondsSinceEpoch(map['logged_at'] as int),
      note: (map['note'] as String?) ?? '',
    );
  }
}
