import '../../data/models/models.dart';
import 'formatters.dart';

enum DietMetricStatus { onTrack, low, high }

class DietVerdict {
  final String label;
  final DietMetricStatus status;

  const DietVerdict({required this.label, required this.status});
}

class WeeklyDietReport {
  final int daysLogged;
  final double avgCalories;
  final double avgProtein;
  final double avgCarbs;
  final double avgFat;
  final DietMetricStatus caloriesStatus;
  final DietMetricStatus proteinStatus;
  final DietMetricStatus carbsStatus;
  final DietMetricStatus fatStatus;
  final List<DietVerdict> verdicts;

  const WeeklyDietReport({
    required this.daysLogged,
    required this.avgCalories,
    required this.avgProtein,
    required this.avgCarbs,
    required this.avgFat,
    required this.caloriesStatus,
    required this.proteinStatus,
    required this.carbsStatus,
    required this.fatStatus,
    required this.verdicts,
  });

  bool get hasData => daysLogged > 0;

  /// Evaluates the previous 7 completed calendar days (excluding incomplete Today),
  /// averaging only across days with food logged.
  static WeeklyDietReport compute(
    List<FoodLog> logs,
    AppSettings settings, {
    DateTime? now,
  }) {
    final refNow = now ?? DateTime.now();
    final today = DateTime(refNow.year, refNow.month, refNow.day);
    final windowDates = <String>{
      for (int i = 1; i <= 7; i++)
        VitalFormatters.dateKey(today.subtract(Duration(days: i))),
    };

    final byDay = <String, List<FoodLog>>{};
    for (final log in logs) {
      if (windowDates.contains(log.date)) {
        byDay.putIfAbsent(log.date, () => []).add(log);
      }
    }

    if (byDay.isEmpty) {
      return const WeeklyDietReport(
        daysLogged: 0,
        avgCalories: 0,
        avgProtein: 0,
        avgCarbs: 0,
        avgFat: 0,
        caloriesStatus: DietMetricStatus.onTrack,
        proteinStatus: DietMetricStatus.onTrack,
        carbsStatus: DietMetricStatus.onTrack,
        fatStatus: DietMetricStatus.onTrack,
        verdicts: [],
      );
    }

    double sumCal = 0, sumP = 0, sumC = 0, sumF = 0;
    for (final dayLogs in byDay.values) {
      final t = MacroTotals.fromLogs(dayLogs);
      sumCal += t.calories;
      sumP += t.protein;
      sumC += t.carbs;
      sumF += t.fat;
    }

    final n = byDay.length;
    final avgCal = sumCal / n;
    final avgP = sumP / n;
    final avgC = sumC / n;
    final avgF = sumF / n;

    final calGoal = settings.dailyCalories.toDouble().clamp(1.0, 20000.0);
    final pGoal = settings.dailyProtein.clamp(1.0, 1000.0);
    final cGoal = settings.dailyCarbs.clamp(1.0, 2000.0);
    final fGoal = settings.dailyFat.clamp(1.0, 1000.0);

    // Smart fitness rules:
    // - Calories: on track within [-15%, +10%]
    // - Protein: on track at >= 90% (extra protein is good)
    // - Carbs & Fat: on track at <= 110%
    final calStatus = avgCal > calGoal * 1.10
        ? DietMetricStatus.high
        : (avgCal < calGoal * 0.85
            ? DietMetricStatus.low
            : DietMetricStatus.onTrack);
    final pStatus =
        avgP < pGoal * 0.90 ? DietMetricStatus.low : DietMetricStatus.onTrack;
    final cStatus =
        avgC > cGoal * 1.10 ? DietMetricStatus.high : DietMetricStatus.onTrack;
    final fStatus =
        avgF > fGoal * 1.10 ? DietMetricStatus.high : DietMetricStatus.onTrack;

    final verdicts = <DietVerdict>[];
    if (pStatus == DietMetricStatus.low) {
      final diff = (pGoal - avgP).round();
      verdicts.add(
        DietVerdict(
          label: 'Protein low (-${diff}g/d)',
          status: DietMetricStatus.low,
        ),
      );
    }
    if (cStatus == DietMetricStatus.high) {
      final diff = (avgC - cGoal).round();
      verdicts.add(
        DietVerdict(
          label: 'Carbs high (+${diff}g/d)',
          status: DietMetricStatus.high,
        ),
      );
    }
    if (fStatus == DietMetricStatus.high) {
      final diff = (avgF - fGoal).round();
      verdicts.add(
        DietVerdict(
          label: 'Fat high (+${diff}g/d)',
          status: DietMetricStatus.high,
        ),
      );
    }
    if (calStatus == DietMetricStatus.high) {
      final diff = (avgCal - calGoal).round();
      verdicts.add(
        DietVerdict(
          label: 'Calories over (+$diff/d)',
          status: DietMetricStatus.high,
        ),
      );
    } else if (calStatus == DietMetricStatus.low) {
      final diff = (calGoal - avgCal).round();
      verdicts.add(
        DietVerdict(
          label: 'Calories low (-$diff/d)',
          status: DietMetricStatus.low,
        ),
      );
    }

    if (verdicts.isEmpty) {
      verdicts.add(
        const DietVerdict(
          label: 'All macros on track',
          status: DietMetricStatus.onTrack,
        ),
      );
    }

    return WeeklyDietReport(
      daysLogged: n,
      avgCalories: avgCal,
      avgProtein: avgP,
      avgCarbs: avgC,
      avgFat: avgF,
      caloriesStatus: calStatus,
      proteinStatus: pStatus,
      carbsStatus: cStatus,
      fatStatus: fStatus,
      verdicts: verdicts,
    );
  }
}

enum WeightPaceStatus { baseline, onPace, slower, maintaining, gaining }

class WeightPaceReport {
  final double targetLossKgPerWeek;
  final double? actualLossKgPerWeek; // positive = losing weight
  final double? totalChangeKg; // negative = lost weight
  final double spanDays;
  final int weighInCount;
  final DateTime? effectiveStartDate;
  final WeightPaceStatus status;

  const WeightPaceReport({
    required this.targetLossKgPerWeek,
    required this.actualLossKgPerWeek,
    required this.totalChangeKg,
    required this.spanDays,
    required this.weighInCount,
    required this.effectiveStartDate,
    required this.status,
  });

  bool get isBaselinePending => status == WeightPaceStatus.baseline;

  /// Computes weekly weight loss pace using OLS linear regression slope
  /// across all weigh-ins on/after [startDate]. Requires >= 7 days span
  /// before leaving baseline benchmark mode.
  static WeightPaceReport compute(
    List<WeightLog> logs, {
    required double targetLossKgPerWeek,
    DateTime? startDate,
  }) {
    final safeTarget = targetLossKgPerWeek.clamp(0.1, 5.0);
    final DateTime? startFloor = startDate != null
        ? DateTime(startDate.year, startDate.month, startDate.day)
        : null;

    final filtered = logs.where((l) {
      if (startFloor == null) return true;
      return !l.loggedAt.isBefore(startFloor);
    }).toList()
      ..sort((a, b) => a.loggedAt.compareTo(b.loggedAt));

    if (filtered.isEmpty) {
      return WeightPaceReport(
        targetLossKgPerWeek: safeTarget,
        actualLossKgPerWeek: null,
        totalChangeKg: null,
        spanDays: 0,
        weighInCount: 0,
        effectiveStartDate: startFloor,
        status: WeightPaceStatus.baseline,
      );
    }

    final first = filtered.first;
    final last = filtered.last;
    final spanDays = last.loggedAt.difference(first.loggedAt).inMinutes / 1440.0;
    final totalChange = filtered.length >= 2 ? last.weightKg - first.weightKg : 0.0;

    if (filtered.length < 2 || spanDays < 7.0) {
      return WeightPaceReport(
        targetLossKgPerWeek: safeTarget,
        actualLossKgPerWeek: null,
        totalChangeKg: filtered.length >= 2 ? totalChange : null,
        spanDays: spanDays,
        weighInCount: filtered.length,
        effectiveStartDate: startFloor ?? first.loggedAt,
        status: WeightPaceStatus.baseline,
      );
    }

    // Ordinary least squares linear regression: weightKg vs. elapsed weeks.
    const minutesPerWeek = 7.0 * 24.0 * 60.0;
    final xs = <double>[];
    final ys = <double>[];
    for (final entry in filtered) {
      xs.add(entry.loggedAt.difference(first.loggedAt).inMinutes / minutesPerWeek);
      ys.add(entry.weightKg);
    }

    final n = xs.length;
    final meanX = xs.reduce((a, b) => a + b) / n;
    final meanY = ys.reduce((a, b) => a + b) / n;

    double num = 0;
    double den = 0;
    for (int i = 0; i < n; i++) {
      final dx = xs[i] - meanX;
      num += dx * (ys[i] - meanY);
      den += dx * dx;
    }

    final slopeKgPerWeek = den > 1e-9 ? num / den : 0.0;
    final lossPerWeek = -slopeKgPerWeek;

    final WeightPaceStatus status;
    if (lossPerWeek >= safeTarget * 0.85) {
      status = WeightPaceStatus.onPace;
    } else if (lossPerWeek > 0.05) {
      status = WeightPaceStatus.slower;
    } else if (lossPerWeek >= -0.05) {
      status = WeightPaceStatus.maintaining;
    } else {
      status = WeightPaceStatus.gaining;
    }

    return WeightPaceReport(
      targetLossKgPerWeek: safeTarget,
      actualLossKgPerWeek: lossPerWeek,
      totalChangeKg: totalChange,
      spanDays: spanDays,
      weighInCount: filtered.length,
      effectiveStartDate: startFloor ?? first.loggedAt,
      status: status,
    );
  }
}

class WeeklyConsistencyReport {
  final int workoutsCompleted;
  final int totalWorkoutSeconds;
  final int completedFasts;
  final int goalMetFasts;
  final Duration averageFastDuration;

  const WeeklyConsistencyReport({
    required this.workoutsCompleted,
    required this.totalWorkoutSeconds,
    required this.completedFasts,
    required this.goalMetFasts,
    required this.averageFastDuration,
  });

  static WeeklyConsistencyReport compute({
    required List<WorkoutLog> workoutLogs,
    required List<FastSession> fastSessions,
    DateTime? now,
  }) {
    final refNow = now ?? DateTime.now();
    final cutoff = refNow.subtract(const Duration(days: 7));

    final recentWorkouts =
        workoutLogs.where((w) => !w.completedAt.isBefore(cutoff)).toList();
    final totalWorkoutSecs = recentWorkouts.fold<int>(
      0,
      (sum, w) => sum + w.totalDurationSeconds,
    );

    final recentFasts = fastSessions
        .where((f) => !f.isActive && !f.endTime!.isBefore(cutoff))
        .toList();

    int totalFastSecs = 0;
    int goalMet = 0;
    for (final f in recentFasts) {
      final dur = f.elapsedAt(f.endTime!);
      totalFastSecs += dur.inSeconds;
      if (dur >= f.targetDuration) goalMet++;
    }

    return WeeklyConsistencyReport(
      workoutsCompleted: recentWorkouts.length,
      totalWorkoutSeconds: totalWorkoutSecs,
      completedFasts: recentFasts.length,
      goalMetFasts: goalMet,
      averageFastDuration: recentFasts.isNotEmpty
          ? Duration(seconds: totalFastSecs ~/ recentFasts.length)
          : Duration.zero,
    );
  }
}
