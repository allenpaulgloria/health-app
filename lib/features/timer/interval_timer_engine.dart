import '../../data/models/models.dart';

enum TimerPhase {
  prep('PREP'),
  work('WORK'),
  rest('REST'),
  roundRest('ROUND REST'),
  cooldown('COOLDOWN'),
  complete('COMPLETE');

  const TimerPhase(this.label);
  final String label;
}

class TimerStep {
  final TimerPhase phase;
  final String title;
  final String subtitle;
  final int durationSeconds;
  final int roundNumber;
  final int totalRounds;
  final int exerciseIndex; // 1-based when applicable, 0 otherwise
  final int totalExercises;
  final String? nextExerciseName;

  const TimerStep({
    required this.phase,
    required this.title,
    required this.subtitle,
    required this.durationSeconds,
    required this.roundNumber,
    required this.totalRounds,
    required this.exerciseIndex,
    required this.totalExercises,
    this.nextExerciseName,
  });
}

/// Pure deterministic compiler & state engine for named-exercise interval workouts.
class IntervalTimerEngine {
  final WorkoutPlan plan;
  late final List<TimerStep> steps;

  int _stepIndex = 0;
  int _remainingSeconds = 0;
  bool _isCompleted = false;

  IntervalTimerEngine(this.plan) {
    steps = compileSteps(plan);
    reset();
  }

  static List<TimerStep> compileSteps(WorkoutPlan plan) {
    final result = <TimerStep>[];
    final exercises = plan.exercises;
    final rounds = plan.rounds < 1 ? 1 : plan.rounds;

    if (plan.prepSeconds > 0) {
      result.add(
        TimerStep(
          phase: TimerPhase.prep,
          title: 'Get Ready',
          subtitle: exercises.isNotEmpty
              ? 'First up: ${exercises.first.name}'
              : 'Prepare to begin',
          durationSeconds: plan.prepSeconds,
          roundNumber: 1,
          totalRounds: rounds,
          exerciseIndex: 0,
          totalExercises: exercises.length,
          nextExerciseName: exercises.isNotEmpty ? exercises.first.name : null,
        ),
      );
    }

    for (int r = 1; r <= rounds; r++) {
      for (int i = 0; i < exercises.length; i++) {
        final ex = exercises[i];
        final isLastInRound = i == exercises.length - 1;
        final isLastOverall = isLastInRound && r == rounds;
        final String? nextName = !isLastInRound
            ? exercises[i + 1].name
            : (r < rounds ? exercises.first.name : null);

        if (ex.workSeconds > 0) {
          result.add(
            TimerStep(
              phase: TimerPhase.work,
              title: ex.name,
              subtitle: rounds > 1
                  ? 'Round $r/$rounds • Exercise ${i + 1}/${exercises.length}'
                  : 'Exercise ${i + 1} of ${exercises.length}',
              durationSeconds: ex.workSeconds,
              roundNumber: r,
              totalRounds: rounds,
              exerciseIndex: i + 1,
              totalExercises: exercises.length,
              nextExerciseName: nextName,
            ),
          );
        }

        if (!isLastInRound && ex.restSeconds > 0) {
          result.add(
            TimerStep(
              phase: TimerPhase.rest,
              title: 'Rest',
              subtitle: nextName != null ? 'Up next: $nextName' : 'Catch your breath',
              durationSeconds: ex.restSeconds,
              roundNumber: r,
              totalRounds: rounds,
              exerciseIndex: i + 1,
              totalExercises: exercises.length,
              nextExerciseName: nextName,
            ),
          );
        }

        if (isLastInRound && !isLastOverall && plan.restBetweenRoundsSeconds > 0) {
          result.add(
            TimerStep(
              phase: TimerPhase.roundRest,
              title: 'Round $r Complete',
              subtitle: 'Round ${r + 1} starts with ${exercises.first.name}',
              durationSeconds: plan.restBetweenRoundsSeconds,
              roundNumber: r,
              totalRounds: rounds,
              exerciseIndex: exercises.length,
              totalExercises: exercises.length,
              nextExerciseName: exercises.first.name,
            ),
          );
        }
      }
    }

    if (plan.cooldownSeconds > 0) {
      result.add(
        TimerStep(
          phase: TimerPhase.cooldown,
          title: 'Cooldown',
          subtitle: 'Stretch & lower your heart rate',
          durationSeconds: plan.cooldownSeconds,
          roundNumber: rounds,
          totalRounds: rounds,
          exerciseIndex: exercises.length,
          totalExercises: exercises.length,
          nextExerciseName: null,
        ),
      );
    }

    return result;
  }

  int get stepIndex => _stepIndex;
  int get remainingSeconds => _remainingSeconds;
  bool get isCompleted => _isCompleted;
  TimerStep? get currentStep =>
      (!_isCompleted && _stepIndex < steps.length) ? steps[_stepIndex] : null;
  TimerStep? get nextStep =>
      (!_isCompleted && _stepIndex + 1 < steps.length) ? steps[_stepIndex + 1] : null;

  int get totalDurationSeconds =>
      steps.fold(0, (sum, step) => sum + step.durationSeconds);

  int get totalRemainingSeconds {
    if (_isCompleted || steps.isEmpty) return 0;
    int sum = _remainingSeconds;
    for (int i = _stepIndex + 1; i < steps.length; i++) {
      sum += steps[i].durationSeconds;
    }
    return sum;
  }

  int get totalElapsedSeconds =>
      (totalDurationSeconds - totalRemainingSeconds).clamp(0, totalDurationSeconds);

  double get overallProgress {
    final total = totalDurationSeconds;
    if (total <= 0) return 1.0;
    return (totalElapsedSeconds / total).clamp(0.0, 1.0);
  }

  double get stepProgress {
    final step = currentStep;
    if (step == null || step.durationSeconds <= 0) return 1.0;
    return (1.0 - (_remainingSeconds / step.durationSeconds)).clamp(0.0, 1.0);
  }

  void reset() {
    if (steps.isEmpty) {
      _stepIndex = 0;
      _remainingSeconds = 0;
      _isCompleted = true;
      return;
    }
    _stepIndex = 0;
    _remainingSeconds = steps.first.durationSeconds;
    _isCompleted = false;
  }

  /// Advances the timer by 1 second. Returns true if the step changed or completed.
  bool tick() {
    if (_isCompleted || steps.isEmpty) return false;
    if (_remainingSeconds > 1) {
      _remainingSeconds--;
      return false;
    }
    return skipNext();
  }

  /// Moves to the next step (or completes if on the final step).
  bool skipNext() {
    if (_isCompleted || steps.isEmpty) return false;
    if (_stepIndex + 1 < steps.length) {
      _stepIndex++;
      _remainingSeconds = steps[_stepIndex].durationSeconds;
      return true;
    }
    _remainingSeconds = 0;
    _isCompleted = true;
    return true;
  }

  /// Moves back to the previous step (or restarts current step if > 2s in).
  void skipPrevious() {
    if (steps.isEmpty) return;
    if (_isCompleted) {
      _isCompleted = false;
      _stepIndex = steps.length - 1;
      _remainingSeconds = steps[_stepIndex].durationSeconds;
      return;
    }
    final step = steps[_stepIndex];
    if (step.durationSeconds - _remainingSeconds > 2) {
      _remainingSeconds = step.durationSeconds;
    } else if (_stepIndex > 0) {
      _stepIndex--;
      _remainingSeconds = steps[_stepIndex].durationSeconds;
    } else {
      _remainingSeconds = step.durationSeconds;
    }
  }

  void addSeconds(int extra) {
    if (_isCompleted) return;
    _remainingSeconds = (_remainingSeconds + extra).clamp(1, 3600);
  }
}
