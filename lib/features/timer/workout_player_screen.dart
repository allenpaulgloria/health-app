import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../data/models/models.dart';
import '../../providers/app_providers.dart';
import 'interval_timer_engine.dart';
import 'timer_audio_service.dart';

class WorkoutPlayerScreen extends ConsumerStatefulWidget {
  final WorkoutPlan plan;

  const WorkoutPlayerScreen({super.key, required this.plan});

  @override
  ConsumerState<WorkoutPlayerScreen> createState() =>
      _WorkoutPlayerScreenState();
}

class _WorkoutPlayerScreenState extends ConsumerState<WorkoutPlayerScreen>
    with WidgetsBindingObserver {
  late final IntervalTimerEngine _engine;
  final TimerAudioService _audio = TimerAudioService();

  Timer? _timer;
  DateTime? _lastTickAt;
  bool _isRunning = false;
  bool _loggedCompletion = false;
  late bool _soundEnabled;
  late bool _ttsEnabled;
  late String _ttsLocale;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _engine = IntervalTimerEngine(widget.plan);
    final settings = ref.read(settingsProvider).valueOrNull ?? const AppSettings();
    _soundEnabled = settings.soundCuesEnabled;
    _ttsEnabled = settings.ttsEnabled;
    _ttsLocale = settings.ttsLocale;
    WakelockPlus.enable();
    _audio.initialize(locale: _ttsLocale).then((_) {
      if (mounted) _start();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    WakelockPlus.disable();
    _audio.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _isRunning && _lastTickAt != null) {
      // Catch up accurately if OS paused periodic ticks while screen locked
      final elapsedSec = DateTime.now().difference(_lastTickAt!).inSeconds;
      if (elapsedSec > 1) {
        _lastTickAt = DateTime.now();
        _advanceBySeconds(elapsedSec);
      }
    }
  }

  void _start() {
    if (_engine.isCompleted) {
      _engine.reset();
      _loggedCompletion = false;
    }
    setState(() => _isRunning = true);
    _lastTickAt = DateTime.now();
    final step = _engine.currentStep;
    if (step != null) {
      _audio.announceStep(
        step,
        soundEnabled: _soundEnabled,
        ttsEnabled: _ttsEnabled,
        locale: _ttsLocale,
      );
    }
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!_isRunning || !mounted) return;
      _lastTickAt = DateTime.now();
      _advanceBySeconds(1);
    });
  }

  void _pause() {
    _timer?.cancel();
    setState(() => _isRunning = false);
  }

  void _advanceBySeconds(int count) {
    bool transitioned = false;
    for (int i = 0; i < count; i++) {
      if (_engine.isCompleted) break;
      final changed = _engine.tick();
      if (changed) transitioned = true;
    }
    if (!mounted) return;
    setState(() {});

    if (_engine.isCompleted) {
      _timer?.cancel();
      _isRunning = false;
      _audio.announceComplete(
        soundEnabled: _soundEnabled,
        ttsEnabled: _ttsEnabled,
        locale: _ttsLocale,
      );
      _logWorkoutCompletion();
      return;
    }

    final step = _engine.currentStep;
    if (transitioned && step != null) {
      _audio.announceStep(
        step,
        soundEnabled: _soundEnabled,
        ttsEnabled: _ttsEnabled,
        locale: _ttsLocale,
      );
    } else if (_engine.remainingSeconds <= 3 && _engine.remainingSeconds >= 1) {
      _audio.playCountdownBeep(soundEnabled: _soundEnabled);
    }
  }

  Future<void> _logWorkoutCompletion() async {
    if (_loggedCompletion) return;
    _loggedCompletion = true;
    await ref.read(workoutLogsProvider.notifier).addLog(
          WorkoutLog(
            workoutId: widget.plan.id,
            workoutName: widget.plan.name,
            completedAt: DateTime.now(),
            totalDurationSeconds: _engine.totalDurationSeconds,
          ),
        );
  }

  Color _phaseColor(TimerPhase phase) {
    return switch (phase) {
      TimerPhase.prep => VitalColors.phasePrep,
      TimerPhase.work => VitalColors.phaseWork,
      TimerPhase.rest => VitalColors.phaseRest,
      TimerPhase.roundRest => const Color(0xFFEA580C),
      TimerPhase.cooldown => VitalColors.phaseCooldown,
      TimerPhase.complete => VitalColors.phaseComplete,
    };
  }

  @override
  Widget build(BuildContext context) {
    final step = _engine.currentStep;
    final next = _engine.nextStep;
    final phase = _engine.isCompleted
        ? TimerPhase.complete
        : (step?.phase ?? TimerPhase.complete);
    final bgColor = _phaseColor(phase);

    return Scaffold(
      backgroundColor: bgColor,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        foregroundColor: Colors.white,
        title: Text(
          widget.plan.name,
          style: const TextStyle(color: Colors.white),
        ),
        actions: [
          IconButton(
            tooltip: _soundEnabled ? 'Mute Beeps' : 'Enable Beeps',
            icon: Icon(
              _soundEnabled
                  ? Icons.volume_up_rounded
                  : Icons.volume_off_rounded,
            ),
            onPressed: () => setState(() => _soundEnabled = !_soundEnabled),
          ),
          IconButton(
            tooltip: _ttsEnabled ? 'Disable Voice Cues' : 'Enable Voice Cues',
            icon: Icon(
              _ttsEnabled
                  ? Icons.record_voice_over_rounded
                  : Icons.voice_over_off_rounded,
            ),
            onPressed: () => setState(() => _ttsEnabled = !_ttsEnabled),
          ),
        ],
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
          child: Column(
            children: [
              // ---- Overall Progress ----
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: LinearProgressIndicator(
                  value: _engine.overallProgress,
                  minHeight: 8,
                  backgroundColor: Colors.white.withValues(alpha: 0.22),
                  valueColor: const AlwaysStoppedAnimation(Colors.white),
                ),
              ),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Elapsed ${VitalFormatters.mmss(_engine.totalElapsedSeconds)}',
                    style: const TextStyle(color: Colors.white70, fontSize: 13),
                  ),
                  Text(
                    'Remaining ${VitalFormatters.mmss(_engine.totalRemainingSeconds)}',
                    style: const TextStyle(color: Colors.white70, fontSize: 13),
                  ),
                ],
              ),
              const Spacer(),

              // ---- Phase Pill & Title ----
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  phase.label,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.5,
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                _engine.isCompleted
                    ? 'Workout Complete!'
                    : (step?.title ?? ''),
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 32,
                  fontWeight: FontWeight.w800,
                  height: 1.15,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                _engine.isCompleted
                    ? 'Session saved to your workout history'
                    : (step?.subtitle ?? ''),
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white70, fontSize: 16),
              ),
              const SizedBox(height: 28),

              // ---- Giant Countdown Display ----
              Text(
                _engine.isCompleted
                    ? 'DONE'
                    : VitalFormatters.mmss(_engine.remainingSeconds),
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 82,
                  fontWeight: FontWeight.w900,
                  fontFeatures: [FontFeature.tabularFigures()],
                  letterSpacing: -2,
                ),
              ),
              const Spacer(),

              // ---- Up Next Banner ----
              if (!_engine.isCompleted && next != null)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Row(
                    children: [
                      const Text(
                        'UP NEXT',
                        style: TextStyle(
                          color: Colors.white70,
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 1.2,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          '${next.title} (${VitalFormatters.compactDuration(next.durationSeconds)})',
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w700,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 20),

              // ---- Playback Controls ----
              if (_engine.isCompleted)
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.white,
                          side: const BorderSide(color: Colors.white70),
                        ),
                        onPressed: _start,
                        icon: const Icon(Icons.replay_rounded),
                        label: const Text('Repeat'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: Colors.white,
                          foregroundColor: bgColor,
                        ),
                        onPressed: () => Navigator.pop(context),
                        icon: const Icon(Icons.check_rounded),
                        label: const Text('Finish'),
                      ),
                    ),
                  ],
                )
              else
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    IconButton(
                      iconSize: 32,
                      color: Colors.white,
                      tooltip: 'Previous',
                      onPressed: () {
                        setState(() => _engine.skipPrevious());
                        final cur = _engine.currentStep;
                        if (cur != null && _isRunning) {
                          _audio.announceStep(
                            cur,
                            soundEnabled: _soundEnabled,
                            ttsEnabled: _ttsEnabled,
                          );
                        }
                      },
                      icon: const Icon(Icons.skip_previous_rounded),
                    ),
                    IconButton(
                      iconSize: 28,
                      color: Colors.white,
                      tooltip: 'Add 10 seconds',
                      onPressed: () => setState(() => _engine.addSeconds(10)),
                      icon: const Icon(Icons.forward_10_rounded),
                    ),
                    SizedBox(
                      width: 76,
                      height: 76,
                      child: FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: Colors.white,
                          foregroundColor: bgColor,
                          shape: const CircleBorder(),
                          padding: EdgeInsets.zero,
                        ),
                        onPressed: _isRunning ? _pause : _start,
                        child: Icon(
                          _isRunning
                              ? Icons.pause_rounded
                              : Icons.play_arrow_rounded,
                          size: 40,
                        ),
                      ),
                    ),
                    IconButton(
                      iconSize: 32,
                      color: Colors.white,
                      tooltip: 'Skip Next',
                      onPressed: () {
                        setState(() => _engine.skipNext());
                        if (_engine.isCompleted) {
                          _timer?.cancel();
                          _isRunning = false;
                          _audio.announceComplete(
                            soundEnabled: _soundEnabled,
                            ttsEnabled: _ttsEnabled,
                          );
                          _logWorkoutCompletion();
                        } else if (_engine.currentStep != null && _isRunning) {
                          _audio.announceStep(
                            _engine.currentStep!,
                            soundEnabled: _soundEnabled,
                            ttsEnabled: _ttsEnabled,
                          );
                        }
                      },
                      icon: const Icon(Icons.skip_next_rounded),
                    ),
                    IconButton(
                      iconSize: 26,
                      color: Colors.white,
                      tooltip: 'Restart',
                      onPressed: () {
                        _engine.reset();
                        _loggedCompletion = false;
                        setState(() {});
                        if (_isRunning && _engine.currentStep != null) {
                          _audio.announceStep(
                            _engine.currentStep!,
                            soundEnabled: _soundEnabled,
                            ttsEnabled: _ttsEnabled,
                          );
                        }
                      },
                      icon: const Icon(Icons.replay_rounded),
                    ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}
