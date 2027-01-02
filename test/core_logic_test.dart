import 'package:flutter_test/flutter_test.dart';
import 'package:health_app/core/utils/formatters.dart';
import 'package:health_app/core/utils/navy_body_fat.dart';
import 'package:health_app/core/utils/weekly_analytics.dart';
import 'package:health_app/data/db/app_database.dart';
import 'package:health_app/data/models/models.dart';
import 'package:health_app/features/timer/interval_timer_engine.dart';
import 'package:health_app/services/gemini_nutrition_service.dart';
import 'package:health_app/services/open_food_facts_service.dart';
import 'package:health_app/services/weigh_in_reminder_service.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  group('IntervalTimerEngine', () {
    test('compiles prep, ordered named exercises across rounds, and cooldown', () {
      final plan = WorkoutPlan(
        name: 'Test Circuit',
        prepSeconds: 10,
        cooldownSeconds: 30,
        rounds: 2,
        restBetweenRoundsSeconds: 20,
        updatedAt: DateTime(2026, 1, 1),
        exercises: const [
          WorkoutExercise(sortOrder: 0, name: 'Push-Ups', workSeconds: 40, restSeconds: 15),
          WorkoutExercise(sortOrder: 1, name: 'Squats', workSeconds: 35, restSeconds: 10),
        ],
      );

      final engine = IntervalTimerEngine(plan);
      // Expected sequence:
      // Prep(10) -> Push-Ups(40) -> Rest(15) -> Squats(35) -> RoundRest(20)
      // -> Push-Ups(40) -> Rest(15) -> Squats(35) -> Cooldown(30)
      expect(engine.steps.length, 9);
      expect(engine.steps[0].phase, TimerPhase.prep);
      expect(engine.steps[1].title, 'Push-Ups');
      expect(engine.steps[2].phase, TimerPhase.rest);
      expect(engine.steps[2].nextExerciseName, 'Squats');
      expect(engine.steps[3].title, 'Squats');
      expect(engine.steps[4].phase, TimerPhase.roundRest);
      expect(engine.steps[5].title, 'Push-Ups');
      expect(engine.steps[8].phase, TimerPhase.cooldown);
      expect(engine.totalDurationSeconds, 10 + 40 + 15 + 35 + 20 + 40 + 15 + 35 + 30);
      expect(plan.totalDurationSeconds, engine.totalDurationSeconds);

      // Tick through entire workout
      int ticks = 0;
      while (!engine.isCompleted && ticks < 500) {
        engine.tick();
        ticks++;
      }
      expect(engine.isCompleted, isTrue);
      expect(ticks, engine.totalDurationSeconds);
    });

    test('omits zero-second prep, rest, and cooldown cleanly', () {
      final plan = WorkoutPlan(
        name: 'Back-to-Back',
        prepSeconds: 0,
        cooldownSeconds: 0,
        rounds: 1,
        updatedAt: DateTime(2026, 1, 1),
        exercises: const [
          WorkoutExercise(sortOrder: 0, name: 'Plank', workSeconds: 30, restSeconds: 0),
          WorkoutExercise(sortOrder: 1, name: 'Lunges', workSeconds: 30, restSeconds: 0),
        ],
      );
      final engine = IntervalTimerEngine(plan);
      expect(engine.steps.length, 2);
      expect(engine.steps[0].title, 'Plank');
      expect(engine.steps[1].title, 'Lunges');
    });
  });

  group('WeightAnalytics & FastingStats', () {
    test('computes moving average, true 7d delta window, and kg/lbs conversions', () {
      final logs = [
        WeightLog(weightKg: 80.0, loggedAt: DateTime(2026, 1, 1)),
        WeightLog(weightKg: 79.0, loggedAt: DateTime(2026, 1, 3)),
        WeightLog(weightKg: 78.0, loggedAt: DateTime(2026, 1, 5)),
      ];
      final trend = WeightAnalytics.computeMovingAverage(logs);
      expect(trend.length, 3);
      expect(trend.last.movingAverageKg, closeTo(79.0, 0.001));
      // Only 4 days span -> no true 7d baseline yet
      expect(WeightAnalytics.deltaOverDays(logs, 7), isNull);

      // Stale 56-day-old baseline must NOT be mislabeled as 7d delta
      final staleLogs = [
        WeightLog(weightKg: 128.0, loggedAt: DateTime(2026, 11, 1)),
        WeightLog(weightKg: 108.0, loggedAt: DateTime(2026, 12, 27)),
      ];
      expect(WeightAnalytics.deltaOverDays(staleLogs, 7), isNull);

      // Adding a true 7-day-later weigh-in computes exact 7d delta (-1.0 kg)
      final trueLogs = [
        ...staleLogs,
        WeightLog(weightKg: 107.0, loggedAt: DateTime(2027, 1, 3)),
      ];
      expect(WeightAnalytics.deltaOverDays(trueLogs, 7), closeTo(-1.0, 0.001));

      final lbs = logs.first.displayWeight(WeightUnit.lbs);
      expect(WeightLog.toKg(lbs, WeightUnit.lbs), closeTo(80.0, 0.001));
    });

    test('computes fasting streak and averages', () {
      final sessions = [
        FastSession(
          startTime: DateTime(2026, 1, 1, 20),
          endTime: DateTime(2026, 1, 2, 10), // 14h (missed 16h)
          targetHours: 16,
        ),
        FastSession(
          startTime: DateTime(2026, 1, 2, 20),
          endTime: DateTime(2026, 1, 3, 13), // 17h (met)
          targetHours: 16,
        ),
        FastSession(
          startTime: DateTime(2026, 1, 3, 20),
          endTime: DateTime(2026, 1, 4, 14), // 18h (met)
          targetHours: 16,
        ),
      ];
      final stats = FastingStats.compute(sessions);
      expect(stats.completedCount, 3);
      expect(stats.goalMetCount, 2);
      expect(stats.currentStreak, 2);
      expect(stats.longestDuration, const Duration(hours: 18));

      final active = FastSession(
        startTime: DateTime(2026, 1, 5, 20),
        targetHours: 16,
      );
      expect(active.reachedGoalAt(DateTime(2026, 1, 6, 11, 59)), isFalse);
      expect(active.reachedGoalAt(DateTime(2026, 1, 6, 12, 0)), isTrue);
    });
  });

  group('GeminiNutritionService parsing', () {
    test('extracts structured items from Interactions v1 steps response', () {
      final apiResponse = {
        'steps': [
          {
            'type': 'model_output',
            'content': [
              {
                'type': 'text',
                'text': '''```json
{
  "items": [
    {"name": "Garlic Rice", "serving_unit": "1 cup", "calories": 265, "protein": 4.8, "carbs": 45.0, "fat": 7.0},
    {"name": "Boiled Eggs", "serving_unit": "2 large", "calories": 156, "protein": 12.6, "carbs": 1.2, "fat": 10.6}
  ]
}
```''',
              }
            ],
          }
        ],
      };

      final text = GeminiNutritionService.extractResponseText(apiResponse);
      expect(text, isNotNull);
      final items = GeminiNutritionService.parseEstimatedItemsJson(text!);
      expect(items.length, 2);
      expect(items.first.name, 'Garlic Rice');
      expect(items.last.calories, 156);

      final combined = EstimatedFoodItem.combine(
        items,
        customName: 'Chicken and Pork Adobo',
      );
      expect(combined.name, 'Chicken and Pork Adobo');
      expect(combined.calories, closeTo(421.0, 0.01));
      expect(combined.protein, closeTo(17.4, 0.01));
    });
  });

  group('AppDatabase full backup & restore round-trip', () {
    test('preserves all raw data across export and restore', () async {
      Future<AppDatabase> openMemDb() async {
        final db = AppDatabase(
          customOpener: () async {
            final d = await databaseFactoryFfi.openDatabase(
              inMemoryDatabasePath,
              options: OpenDatabaseOptions(
                version: 1,
                onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
                onCreate: (db, _) => AppDatabase.createSchema(db),
              ),
            );
            return d;
          },
        );
        return db;
      }

      final db1 = await openMemDb();
      await db1.saveSettings(const AppSettings(dailyCalories: 2350, dailyProtein: 165));
      final foodId = await db1.upsertFood(
        const FoodItem(
          name: 'Chicken Adobo',
          brand: 'Homemade',
          servingUnit: '1 bowl',
          calories: 320,
          protein: 28,
          carbs: 6,
          fat: 20,
          source: 'custom',
        ),
      );
      await db1.insertFoodLog(
        FoodLog(
          date: '2026-12-28',
          mealType: MealType.lunch,
          foodId: foodId,
          foodName: 'Chicken Adobo',
          servings: 1.5,
          calories: 480,
          protein: 42,
          carbs: 9,
          fat: 30,
          loggedAt: DateTime(2026, 12, 28, 12, 30),
        ),
      );
      await db1.insertFastSession(
        FastSession(
          startTime: DateTime(2026, 12, 27, 20),
          endTime: DateTime(2026, 12, 28, 12),
          targetHours: 16,
        ),
      );
      await db1.saveWorkoutPlan(
        WorkoutPlan(
          name: 'Custom HIIT',
          prepSeconds: 15,
          cooldownSeconds: 45,
          rounds: 3,
          updatedAt: DateTime(2026, 12, 28),
          exercises: const [
            WorkoutExercise(sortOrder: 0, name: 'Burpees', workSeconds: 30, restSeconds: 15),
            WorkoutExercise(sortOrder: 1, name: 'Plank', workSeconds: 45, restSeconds: 15),
          ],
        ),
      );
      await db1.upsertWeightLog(
        WeightLog(weightKg: 74.2, loggedAt: DateTime(2026, 12, 28, 7), note: 'Morning'),
      );

      final snapshot = await db1.exportFullSnapshot();
      await db1.close();

      final db2 = await openMemDb();
      await db2.restoreFullSnapshot(snapshot);

      final settings = await db2.getSettings();
      final logs = await db2.getFoodLogsForDate('2026-12-28');
      final fasts = await db2.getFastSessions();
      final workouts = await db2.getWorkouts();
      final weights = await db2.getWeightLogs();

      expect(settings.dailyCalories, 2350);
      expect(logs.length, 1);
      expect(logs.first.calories, 480);
      expect(fasts.length, 1);
      expect(workouts.length, 1);
      expect(workouts.first.exercises.map((e) => e.name).toList(), ['Burpees', 'Plank']);
      expect(weights.length, 1);
      expect(weights.first.weightKg, 74.2);

      await db2.close();
    });

    test('saveAiFoodOffline deduplicates and caps cached AI foods at 100', () async {
      final db = AppDatabase(
        customOpener: () async => databaseFactoryFfi.openDatabase(
          inMemoryDatabasePath,
          options: OpenDatabaseOptions(
            version: 1,
            onConfigure: (d) => d.execute('PRAGMA foreign_keys = ON'),
            onCreate: (d, _) => AppDatabase.createSchema(d),
          ),
        ),
      );

      // Insert 105 unique AI foods + 1 duplicate name update
      for (int i = 1; i <= 105; i++) {
        await db.saveAiFoodOffline(
          FoodItem(
            name: 'AI Dish $i',
            calories: 200 + i.toDouble(),
            protein: 20,
            carbs: 15,
            fat: 8,
            source: 'ai',
            lastUsedAt: DateTime(2026, 1, 1).add(Duration(minutes: i)),
          ),
          maxAiFoods: 100,
        );
      }
      // Re-saving an existing AI dish name should update in-place, not duplicate
      await db.saveAiFoodOffline(
        FoodItem(
          name: 'ai dish 105',
          calories: 450,
          protein: 35,
          carbs: 20,
          fat: 18,
          source: 'ai',
          lastUsedAt: DateTime(2026, 1, 2),
        ),
        maxAiFoods: 100,
      );

      final all = await db.searchFoods('', limit: 200);
      final aiItems = all.where((f) => f.source == 'ai').toList();
      expect(aiItems.length, 100);
      expect(aiItems.any((f) => f.name == 'AI Dish 1'), isFalse);
      expect(aiItems.any((f) => f.name == 'AI Dish 5'), isFalse);
      expect(aiItems.any((f) => f.name == 'AI Dish 6'), isTrue);
      final updated105 = aiItems.firstWhere(
        (f) => f.name.toLowerCase() == 'ai dish 105',
      );
      expect(updated105.calories, 450);

      await db.close();
    });
  });

  group('WeeklyAnalytics & WeighInReminderService', () {
    test('WeeklyDietReport excludes Today, skips unlogged days, applies smart rules', () {
      final now = DateTime(2026, 12, 30, 10, 0); // Today is Dec 30
      const settings = AppSettings(
        dailyCalories: 2000,
        dailyProtein: 140,
        dailyCarbs: 200,
        dailyFat: 65,
      );
      final logs = [
        // Today (Dec 30) — MUST be excluded
        FoodLog(
          date: '2026-12-30',
          mealType: MealType.breakfast,
          foodName: 'Coffee',
          calories: 100,
          protein: 5,
          carbs: 10,
          fat: 2,
          loggedAt: now,
        ),
        // Yesterday (Dec 29) — low protein (100g), high carbs (260g)
        FoodLog(
          date: '2026-12-29',
          mealType: MealType.lunch,
          foodName: 'Meal A',
          calories: 2050,
          protein: 100,
          carbs: 260,
          fat: 60,
          loggedAt: DateTime(2026, 12, 29, 13),
        ),
        // Dec 27 — also low protein (110g), high carbs (240g)
        FoodLog(
          date: '2026-12-27',
          mealType: MealType.dinner,
          foodName: 'Meal B',
          calories: 1950,
          protein: 110,
          carbs: 240,
          fat: 62,
          loggedAt: DateTime(2026, 12, 27, 19),
        ),
        // Outside 7-day window (Dec 20) — MUST be excluded
        FoodLog(
          date: '2026-12-20',
          mealType: MealType.dinner,
          foodName: 'Old Meal',
          calories: 4000,
          protein: 200,
          carbs: 500,
          fat: 150,
          loggedAt: DateTime(2026, 12, 20, 19),
        ),
      ];

      final report = WeeklyDietReport.compute(logs, settings, now: now);
      expect(report.daysLogged, 2);
      expect(report.avgCalories, closeTo(2000, 0.1));
      expect(report.avgProtein, closeTo(105, 0.1));
      expect(report.avgCarbs, closeTo(250, 0.1));
      expect(report.caloriesStatus, DietMetricStatus.onTrack);
      expect(report.proteinStatus, DietMetricStatus.low);
      expect(report.carbsStatus, DietMetricStatus.high);
      expect(report.fatStatus, DietMetricStatus.onTrack);
      expect(report.verdicts.any((v) => v.label.contains('Protein low')), isTrue);
      expect(report.verdicts.any((v) => v.label.contains('Carbs high')), isTrue);
    });

    test('WeeklyDietReport treats extra protein as on-track', () {
      final now = DateTime(2026, 12, 30, 10, 0);
      const settings = AppSettings(
        dailyCalories: 2000,
        dailyProtein: 140,
        dailyCarbs: 200,
        dailyFat: 65,
      );
      final logs = [
        FoodLog(
          date: '2026-12-29',
          mealType: MealType.dinner,
          foodName: 'High Protein Day',
          calories: 1980,
          protein: 190,
          carbs: 160,
          fat: 55,
          loggedAt: DateTime(2026, 12, 29, 18),
        ),
      ];
      final report = WeeklyDietReport.compute(logs, settings, now: now);
      expect(report.proteinStatus, DietMetricStatus.onTrack);
      expect(report.verdicts.single.label, 'All macros on track');
    });

    test('WeightPaceReport handles baseline mode, startDate filter, and OLS trend', () {
      // < 7 days -> baseline pending
      final earlyLogs = [
        WeightLog(weightKg: 85.0, loggedAt: DateTime(2026, 12, 26)),
        WeightLog(weightKg: 84.5, loggedAt: DateTime(2026, 12, 29)),
      ];
      final early = WeightPaceReport.compute(
        earlyLogs,
        targetLossKgPerWeek: 1.0,
      );
      expect(early.isBaselinePending, isTrue);
      expect(early.targetLossKgPerWeek, 1.0);
      expect(early.totalChangeKg, closeTo(-0.5, 0.01));

      // >= 7 days with an old pre-move weigh-in filtered out via startDate
      final fullLogs = [
        WeightLog(weightKg: 95.0, loggedAt: DateTime(2026, 11, 1)), // pre-move
        WeightLog(weightKg: 85.0, loggedAt: DateTime(2026, 12, 1)),
        WeightLog(weightKg: 84.0, loggedAt: DateTime(2026, 12, 8)),
        WeightLog(weightKg: 83.0, loggedAt: DateTime(2026, 12, 15)),
      ];
      final pace = WeightPaceReport.compute(
        fullLogs,
        targetLossKgPerWeek: 1.0,
        startDate: DateTime(2026, 12, 1),
      );
      expect(pace.isBaselinePending, isFalse);
      expect(pace.weighInCount, 3);
      expect(pace.actualLossKgPerWeek, closeTo(1.0, 0.01));
      expect(pace.status, WeightPaceStatus.onPace);
    });

    test('WeeklyConsistencyReport aggregates 7-day workouts and completed fasts', () {
      final now = DateTime(2026, 12, 30, 12);
      final workouts = [
        WorkoutLog(
          workoutName: 'HIIT',
          completedAt: DateTime(2026, 12, 29, 8),
          totalDurationSeconds: 1200,
        ),
        WorkoutLog(
          workoutName: 'Core',
          completedAt: DateTime(2026, 12, 25, 8),
          totalDurationSeconds: 600,
        ),
        WorkoutLog(
          workoutName: 'Old',
          completedAt: DateTime(2026, 12, 10, 8),
          totalDurationSeconds: 1800,
        ),
      ];
      final fasts = [
        FastSession(
          startTime: DateTime(2026, 12, 28, 20),
          endTime: DateTime(2026, 12, 29, 12),
          targetHours: 16,
        ),
        FastSession(
          startTime: DateTime(2026, 12, 29, 20), // active, excluded
          targetHours: 16,
        ),
      ];
      final consistency = WeeklyConsistencyReport.compute(
        workoutLogs: workouts,
        fastSessions: fasts,
        now: now,
      );
      expect(consistency.workoutsCompleted, 2);
      expect(consistency.totalWorkoutSeconds, 1800);
      expect(consistency.completedFasts, 1);
      expect(consistency.averageFastDuration, const Duration(hours: 16));
    });

    test('AppSettings serializes new dashboard & reminder fields and schedules next weekday', () {
      final original = AppSettings(
        targetWeeklyLossKg: 1.25,
        weightPaceStartDate: DateTime(2026, 12, 30),
        weighInReminderEnabled: true,
        weighInReminderWeekday: DateTime.monday,
        weighInReminderHour: 7,
        weighInReminderMinute: 30,
      );
      final restored = AppSettings.fromKeyValueMap(original.toKeyValueMap());
      expect(restored.targetWeeklyLossKg, 1.25);
      expect(restored.weightPaceStartDate, DateTime(2026, 12, 30));
      expect(restored.weighInReminderEnabled, isTrue);
      expect(restored.weighInReminderWeekday, DateTime.monday);
      expect(restored.weighInReminderHour, 7);
      expect(restored.weighInReminderMinute, 30);

      tz_data.initializeTimeZones();
      tz.setLocalLocation(tz.UTC);
      // Dec 30, 2026 is Wednesday -> next Sunday 08:00 is Jan 3, 2027 08:00
      final nextSun = WeighInReminderService.nextInstanceOfWeekdayTime(
        weekday: DateTime.sunday,
        hour: 8,
        minute: 0,
        now: tz.TZDateTime(tz.UTC, 2026, 12, 30, 12, 0),
      );
      expect(nextSun.weekday, DateTime.sunday);
      expect(nextSun.year, 2027);
      expect(nextSun.month, 1);
      expect(nextSun.day, 3);
      expect(nextSun.hour, 8);

      final nextDaily = WeighInReminderService.nextInstanceOfDailyTime(
        hour: 9,
        minute: 30,
        now: tz.TZDateTime(tz.UTC, 2026, 12, 30, 12, 0),
      );
      expect(nextDaily.day, 31);
      expect(nextDaily.hour, 9);
      expect(nextDaily.minute, 30);
    });

    test('NavyBodyFatCalculator computes male body fat %, category, and lean/fat mass', () {
      // Standard reference: height 178cm, neck 38cm, waist 90cm -> ~19.0% (Average)
      final res = NavyBodyFatCalculator.calculateMale(
        neckCm: 38.0,
        waistCm: 90.0,
        heightCm: 178.0,
        weightKg: 80.0,
      );
      expect(res, isNotNull);
      expect(res!.bodyFatPct, inInclusiveRange(17.5, 20.5));
      expect(res.category, 'Average');
      expect(res.fatMassKg! + res.leanMassKg!, closeTo(80.0, 0.01));

      // Invalid when waist <= neck
      expect(
        NavyBodyFatCalculator.calculateMale(
          neckCm: 40.0,
          waistCm: 39.0,
          heightCm: 178.0,
        ),
        isNull,
      );
    });

    test('AppDatabase v2 persists and round-trips body_fat_logs, med_items, and med_logs', () async {
      Future<AppDatabase> openMemDb() async {
        return AppDatabase(
          customOpener: () async => databaseFactoryFfi.openDatabase(
            inMemoryDatabasePath,
            options: OpenDatabaseOptions(
              version: AppDatabase.schemaVersion,
              onConfigure: (d) => d.execute('PRAGMA foreign_keys = ON'),
              onCreate: (d, _) => AppDatabase.createSchema(d),
            ),
          ),
        );
      }

      final db1 = await openMemDb();
      await db1.upsertBodyFatLog(
        BodyFatLog(
          neckCm: 38,
          waistCm: 88,
          heightCm: 176,
          bodyFatPct: 18.2,
          loggedAt: DateTime(2026, 12, 31, 8),
        ),
      );
      final medId = await db1.upsertMedItem(
        MedItem(
          name: 'Creatine',
          dosage: '5g',
          category: MedCategory.supplement,
          cadence: MedCadence.daily,
          reminderEnabled: true,
          reminderHour: 8,
          reminderMinute: 30,
          createdAt: DateTime(2026, 12, 31),
        ),
      );
      await db1.upsertMedLog(
        MedLog(
          medItemId: medId,
          medName: 'Creatine',
          dosage: '5g',
          takenAt: DateTime(2026, 12, 31, 8, 35),
        ),
      );

      final snapshot = await db1.exportFullSnapshot();
      await db1.close();

      final db2 = await openMemDb();
      await db2.restoreFullSnapshot(snapshot);
      final bf = await db2.getBodyFatLogs();
      final meds = await db2.getMedItems();
      final medLogs = await db2.getMedLogs();

      expect(bf.length, 1);
      expect(bf.first.bodyFatPct, closeTo(18.2, 0.01));
      expect(meds.length, 1);
      expect(meds.first.name, 'Creatine');
      expect(meds.first.reminderEnabled, isTrue);
      expect(medLogs.length, 1);
      expect(medLogs.first.medName, 'Creatine');
      await db2.close();
    });

    test('OpenFoodFactsService parses kJ, scaled serving_quantity, and detects empty nutriments', () {
      // Partial serving kcal + 100g macros + serving_quantity=50g
      final partial = OpenFoodFactsService.parseProductJson('12345', {
        'status': 1,
        'product': {
          'product_name': 'Protein Oats',
          'brands': 'Acme',
          'serving_size': '50 g',
          'serving_quantity': 50,
          'nutriments': {
            'energy-kj_100g': 1673.6, // ~400 kcal per 100g -> 200 kcal per 50g
            'proteins_100g': 20, // -> 10g per 50g
            'carbohydrates_100g': 60, // -> 30g per 50g
            'fat_100g': 8, // -> 4g per 50g
          },
        },
      });
      expect(partial, isNotNull);
      expect(OpenFoodFactsService.hasNutritionData(partial!), isTrue);
      expect(partial.calories, closeTo(200.0, 0.5));
      expect(partial.protein, closeTo(10.0, 0.1));
      expect(partial.carbs, closeTo(30.0, 0.1));
      expect(partial.fat, closeTo(4.0, 0.1));

      // Product exists in Open Food Facts without any nutriments entered yet
      final empty = OpenFoodFactsService.parseProductJson('99999', {
        'status': 1,
        'product': {
          'product_name': 'Local Snack',
          'brands': 'LocalBrand',
          'nutriments': {},
        },
      });
      expect(empty, isNotNull);
      expect(OpenFoodFactsService.hasNutritionData(empty!), isFalse);
    });
  });
}
