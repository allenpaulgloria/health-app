import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'interval_timer_engine.dart';

/// Plays bundled WAV chimes/beeps and optional TTS exercise announcements.
class TimerAudioService {
  final AudioPlayer _player = AudioPlayer();
  final FlutterTts _tts = FlutterTts();
  bool _initialized = false;

  Future<void> initialize() async {
    if (_initialized) return;
    try {
      await _player.setAudioContext(
        AudioContext(
          android: const AudioContextAndroid(
            isSpeakerphoneOn: false,
            stayAwake: true,
            contentType: AndroidContentType.sonification,
            usageType: AndroidUsageType.assistanceSonification,
            audioFocus: AndroidAudioFocus.gainTransientMayDuck,
          ),
        ),
      );
      await _tts.setLanguage('en-US');
      await _tts.setSpeechRate(0.52);
      await _tts.setPitch(1.0);
      _initialized = true;
    } catch (e) {
      debugPrint('TimerAudioService init note: $e');
    }
  }

  Future<void> playCountdownBeep({required bool soundEnabled}) async {
    HapticFeedback.selectionClick();
    if (!soundEnabled) return;
    await initialize();
    try {
      await _player.stop();
      await _player.play(AssetSource('sounds/countdown_beep.wav'));
    } catch (e) {
      debugPrint('Countdown beep error: $e');
    }
  }

  Future<void> announceStep(
    TimerStep step, {
    required bool soundEnabled,
    required bool ttsEnabled,
  }) async {
    HapticFeedback.mediumImpact();
    await initialize();

    if (soundEnabled) {
      final asset = switch (step.phase) {
        TimerPhase.prep => 'sounds/countdown_beep.wav',
        TimerPhase.work => 'sounds/work_start.wav',
        TimerPhase.rest || TimerPhase.roundRest => 'sounds/rest_start.wav',
        TimerPhase.cooldown => 'sounds/rest_start.wav',
        TimerPhase.complete => 'sounds/workout_complete.wav',
      };
      try {
        await _player.stop();
        await _player.play(AssetSource(asset));
      } catch (e) {
        debugPrint('Phase chime error: $e');
      }
    }

    if (ttsEnabled) {
      final spoken = switch (step.phase) {
        TimerPhase.prep => step.nextExerciseName != null
            ? 'Get ready. First exercise: ${step.nextExerciseName}'
            : 'Get ready',
        TimerPhase.work => step.title,
        TimerPhase.rest => step.nextExerciseName != null
            ? 'Rest. Next up: ${step.nextExerciseName}'
            : 'Rest',
        TimerPhase.roundRest => step.nextExerciseName != null
            ? 'Round complete. Rest. Next round starts with ${step.nextExerciseName}'
            : 'Round complete. Rest',
        TimerPhase.cooldown => 'Cooldown. Great work.',
        TimerPhase.complete => 'Workout complete!',
      };
      try {
        await _tts.stop();
        await _tts.speak(spoken);
      } catch (e) {
        debugPrint('TTS error: $e');
      }
    }
  }

  Future<void> announceComplete({
    required bool soundEnabled,
    required bool ttsEnabled,
  }) async {
    HapticFeedback.heavyImpact();
    await initialize();
    if (soundEnabled) {
      try {
        await _player.stop();
        await _player.play(AssetSource('sounds/workout_complete.wav'));
      } catch (e) {
        debugPrint('Complete chime error: $e');
      }
    }
    if (ttsEnabled) {
      try {
        await _tts.stop();
        await _tts.speak('Workout complete! Great job.');
      } catch (e) {
        debugPrint('TTS complete error: $e');
      }
    }
  }

  Future<void> dispose() async {
    await _tts.stop();
    await _player.dispose();
  }
}
