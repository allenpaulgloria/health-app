import 'dart:math' as math;

class NavyBodyFatResult {
  final double bodyFatPct;
  final String category;
  final double? fatMassKg;
  final double? leanMassKg;

  const NavyBodyFatResult({
    required this.bodyFatPct,
    required this.category,
    this.fatMassKg,
    this.leanMassKg,
  });
}

/// Male U.S. Navy body fat percentage calculator (Hodgdon & Beckett equation).
class NavyBodyFatCalculator {
  NavyBodyFatCalculator._();

  /// Computes male U.S. Navy Body Fat % from measurements in centimeters.
  /// Returns null if inputs are invalid (e.g. waist <= neck or height <= 0).
  static NavyBodyFatResult? calculateMale({
    required double neckCm,
    required double waistCm,
    required double heightCm,
    double? weightKg,
  }) {
    if (neckCm <= 0 || waistCm <= 0 || heightCm <= 0) return null;
    final diff = waistCm - neckCm;
    if (diff <= 0.5) return null;

    final logDiff = math.log(diff) / math.ln10;
    final logHeight = math.log(heightCm) / math.ln10;
    final denom = 1.0324 - 0.19077 * logDiff + 0.15456 * logHeight;
    if (denom <= 0) return null;

    final rawPct = (495.0 / denom) - 450.0;
    final clamped = rawPct.clamp(2.0, 60.0);
    final rounded = double.parse(clamped.toStringAsFixed(1));

    double? fatKg;
    double? leanKg;
    if (weightKg != null && weightKg > 0) {
      fatKg = weightKg * (rounded / 100.0);
      leanKg = weightKg - fatKg;
    }

    return NavyBodyFatResult(
      bodyFatPct: rounded,
      category: categoryForMale(rounded),
      fatMassKg: fatKg,
      leanMassKg: leanKg,
    );
  }

  /// Standard ACE male body fat categories.
  static String categoryForMale(double pct) {
    if (pct < 6.0) return 'Essential Fat';
    if (pct < 14.0) return 'Athletic';
    if (pct < 18.0) return 'Fitness';
    if (pct < 25.0) return 'Average';
    return 'Obese';
  }
}
