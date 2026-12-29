import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'interval_timer_engine.dart';

/// Plays bundled WAV chimes/beeps and loud, clear TTS exercise announcements.
class TimerAudioService {
  static const Map<String, String> supportedVoiceLocales = {
    'en-IN': 'English (India)',
    'en-US': 'English (US)',
    'en-GB': 'English (UK)',
    'en-AU': 'English (Australia)',
  };

  final AudioPlayer _player = AudioPlayer();
  final FlutterTts _tts = FlutterTts();
  bool _initialized = false;
  String _currentLocale = 'en-IN';

  Future<void> initialize({String locale = 'en-IN'}) async {
    if (_initialized && _currentLocale == locale) return;
    try {
      if (!_initialized) {
        // Use media stream with no competing focus grab on the short WAV chimes
        // so Android never ducks our own TTS voice announcements.
        await _player.setAudioContext(
          AudioContext(
            android: const AudioContextAndroid(
              isSpeakerphoneOn: false,
              stayAwake: true,
              contentType: AndroidContentType.music,
              usageType: AndroidUsageType.media,
              audioFocus: AndroidAudioFocus.none,
            ),
          ),
        );
        await _player.setVolume(0.85);
        await _tts.setSpeechRate(0.50);
        await _tts.setPitch(1.0);
        await _tts.setVolume(1.0);
        await _tts.awaitSpeakCompletion(false);
        _initialized = true;
      }
      await _applyLocaleVoice(locale);
    } catch (e) {
      debugPrint('TimerAudioService init note: $e');
    }
  }

  Future<void> _applyLocaleVoice(String locale) async {
    _currentLocale = locale;
    try {
      await _tts.setLanguage(locale);
      final normalizedTarget = locale.toLowerCase().replaceAll('_', '-');
      final dynamic rawVoices = await _tts.getVoices;
      if (rawVoices is List) {
        final matches = <Map<String, String>>[];
        for (final v in rawVoices) {
          if (v is! Map) continue;
          final vLocale = (v['locale']?.toString() ?? '')
              .toLowerCase()
              .replaceAll('_', '-');
          final vName = v['name']?.toString() ?? '';
          if (vLocale == normalizedTarget && vName.isNotEmpty) {
            matches.add({
              'name': vName,
              'locale': v['locale'].toString(),
            });
          }
        }
        if (matches.isNotEmpty) {
          // Prefer offline/local voices so workouts remain loud & reliable offline.
          final preferred = matches.firstWhere(
            (m) => m['name']!.toLowerCase().contains('local'),
            orElse: () => matches.first,
          );
          await _tts.setVoice(preferred);
        }
      }
    } catch (e) {
      debugPrint('TTS voice selection note ($locale): $e');
    }
  }

  Future<void> speakText(String text, {String? locale}) async {
    await initialize(locale: locale ?? _currentLocale);
    try {
      await _tts.stop();
      await _tts.setVolume(1.0);
      await _tts.speak(text, focus: true);
    } catch (e) {
      debugPrint('TTS speak error: $e');
    }
  }

  Future<void> playCountdownBeep({required bool soundEnabled}) async {
    HapticFeedback.selectionClick();
    if (!soundEnabled) return;
    await initialize(locale: _currentLocale);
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
    String? locale,
  }) async {
    HapticFeedback.mediumImpact();
    await initialize(locale: locale ?? _currentLocale);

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
      if (soundEnabled) {
        // Short gap so the chime finishes before the voice speaks at full volume.
        await Future<void>.delayed(const Duration(milliseconds: 280));
      }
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
      await speakText(spoken, locale: locale ?? _currentLocale);
    }
  }

  Future<void> announceComplete({
    required bool soundEnabled,
    required bool ttsEnabled,
    String? locale,
  }) async {
    HapticFeedback.heavyImpact();
    await initialize(locale: locale ?? _currentLocale);
    if (soundEnabled) {
      try {
        await _player.stop();
        await _player.play(AssetSource('sounds/workout_complete.wav'));
      } catch (e) {
        debugPrint('Complete chime error: $e');
      }
    }
    if (ttsEnabled) {
      if (soundEnabled) {
        await Future<void>.delayed(const Duration(milliseconds: 450));
      }
      await speakText(
        'Workout complete! Great job.',
        locale: locale ?? _currentLocale,
      );
    }
  }

  Future<void> dispose() async {
    await _tts.stop();
    await _player.dispose();
  }
}
