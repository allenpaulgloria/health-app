import 'package:intl/intl.dart';
import '../../data/models/models.dart';

class VitalFormatters {
  VitalFormatters._();

  static String dateKey(DateTime dt) => DateFormat('yyyy-MM-dd').format(dt);

  static String friendlyDate(DateTime dt) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final target = DateTime(dt.year, dt.month, dt.day);
    final diff = target.difference(today).inDays;
    if (diff == 0) return 'Today';
    if (diff == -1) return 'Yesterday';
    if (diff == 1) return 'Tomorrow';
    return DateFormat('EEE, MMM d').format(dt);
  }

  static String dateTimeShort(DateTime dt) =>
      DateFormat('MMM d, h:mm a').format(dt);

  static String hms(Duration d) {
    final total = d.inSeconds.clamp(0, 999 * 3600);
    final h = total ~/ 3600;
    final m = (total % 3600) ~/ 60;
    final s = total % 60;
    return '${h.toString().padLeft(2, '0')}:'
        '${m.toString().padLeft(2, '0')}:'
        '${s.toString().padLeft(2, '0')}';
  }

  static String mmss(int seconds) {
    final safe = seconds < 0 ? 0 : seconds;
    final m = safe ~/ 60;
    final s = safe % 60;
    return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }

  static String compactDuration(int seconds) {
    final safe = seconds < 0 ? 0 : seconds;
    final h = safe ~/ 3600;
    final m = (safe % 3600) ~/ 60;
    final s = safe % 60;
    if (h > 0) return '${h}h ${m}m';
    if (m > 0 && s > 0) return '${m}m ${s}s';
    if (m > 0) return '${m}m';
    return '${s}s';
  }

  static String weightValue(double kg, WeightUnit unit) {
    final val = unit == WeightUnit.lbs ? kg * 2.2046226218 : kg;
    return '${val.toStringAsFixed(1)} ${unit.name}';
  }

  static String weightDelta(double deltaKg, WeightUnit unit) {
    final val = unit == WeightUnit.lbs ? deltaKg * 2.2046226218 : deltaKg;
    final sign = val > 0.05 ? '+' : '';
    return '$sign${val.toStringAsFixed(1)} ${unit.name}';
  }

  static String macro(double g) => '${g.toStringAsFixed(g >= 100 ? 0 : 1)}g';
}

class WeightTrendPoint {
  final WeightLog log;
  final double movingAverageKg;

  const WeightTrendPoint({
    required this.log,
    required this.movingAverageKg,
  });
}

class WeightAnalytics {
  WeightAnalytics._();

  /// Computes a 7-day time-window moving average for each chronological weigh-in.
  static List<WeightTrendPoint> computeMovingAverage(
    List<WeightLog> logs, {
    int windowDays = 7,
  }) {
    if (logs.isEmpty) return const [];
    final sorted = [...logs]..sort((a, b) => a.loggedAt.compareTo(b.loggedAt));
    final result = <WeightTrendPoint>[];
    for (int i = 0; i < sorted.length; i++) {
      final current = sorted[i];
      final cutoff = current.loggedAt.subtract(Duration(days: windowDays));
      double sum = 0;
      int count = 0;
      for (int j = i; j >= 0; j--) {
        if (sorted[j].loggedAt.isBefore(cutoff)) break;
        sum += sorted[j].weightKg;
        count++;
      }
      result.add(
        WeightTrendPoint(
          log: current,
          movingAverageKg: count > 0 ? sum / count : current.weightKg,
        ),
      );
    }
    return result;
  }

  /// Delta in kg between latest log and the closest log near [days] ago.
  /// Returns null if no baseline weigh-in exists within a realistic window
  /// around [days] prior to the latest weigh-in (never mislabels all-time change).
  static double? deltaOverDays(List<WeightLog> logs, int days) {
    if (logs.length < 2 || days <= 0) return null;
    final sorted = [...logs]..sort((a, b) => a.loggedAt.compareTo(b.loggedAt));
    final latest = sorted.last;

    final minDays = days == 7 ? 5.0 : (days * 0.75);
    final maxDays = days == 7 ? 11.0 : (days * 1.35);

    WeightLog? bestBaseline;
    double bestDiffFromTarget = double.infinity;

    for (int i = 0; i < sorted.length - 1; i++) {
      final entry = sorted[i];
      final ageDays =
          latest.loggedAt.difference(entry.loggedAt).inMinutes / 1440.0;
      if (ageDays < minDays || ageDays > maxDays) continue;
      final diffFromTarget = (ageDays - days).abs();
      if (diffFromTarget < bestDiffFromTarget) {
        bestDiffFromTarget = diffFromTarget;
        bestBaseline = entry;
      }
    }

    if (bestBaseline == null) return null;
    return latest.weightKg - bestBaseline.weightKg;
  }
}

class FastingStats {
  final int completedCount;
  final int goalMetCount;
  final int currentStreak;
  final Duration averageDuration;
  final Duration longestDuration;

  const FastingStats({
    this.completedCount = 0,
    this.goalMetCount = 0,
    this.currentStreak = 0,
    this.averageDuration = Duration.zero,
    this.longestDuration = Duration.zero,
  });

  static FastingStats compute(List<FastSession> sessions) {
    final completed = sessions.where((s) => !s.isActive).toList()
      ..sort((a, b) => b.startTime.compareTo(a.startTime));
    if (completed.isEmpty) return const FastingStats();

    int totalSeconds = 0;
    int longestSeconds = 0;
    int goalMet = 0;
    int streak = 0;
    bool streakBroken = false;

    for (final s in completed) {
      final dur = s.elapsedAt(s.endTime!);
      final secs = dur.inSeconds;
      totalSeconds += secs;
      if (secs > longestSeconds) longestSeconds = secs;
      final met = dur >= s.targetDuration;
      if (met) {
        goalMet++;
        if (!streakBroken) streak++;
      } else {
        streakBroken = true;
      }
    }

    return FastingStats(
      completedCount: completed.length,
      goalMetCount: goalMet,
      currentStreak: streak,
      averageDuration: Duration(seconds: totalSeconds ~/ completed.length),
      longestDuration: Duration(seconds: longestSeconds),
    );
  }
}
