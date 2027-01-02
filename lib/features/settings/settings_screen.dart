import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../data/models/models.dart';
import '../../providers/app_providers.dart';
import '../../services/backup_service.dart';
import '../../services/gemini_nutrition_service.dart';
import '../../services/weigh_in_reminder_service.dart';
import '../timer/timer_audio_service.dart';
import '../tracking/meds_tab.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  final _calCtrl = TextEditingController();
  final _proteinCtrl = TextEditingController();
  final _carbsCtrl = TextEditingController();
  final _fatCtrl = TextEditingController();
  final _goalWeightCtrl = TextEditingController();
  final _targetPaceCtrl = TextEditingController();
  final _apiKeyCtrl = TextEditingController();

  bool _loadedFields = false;
  bool _hasSavedApiKey = false;
  bool _obscureApiKey = true;
  bool _busyBackup = false;
  String? _googleEmail;
  final TimerAudioService _voicePreview = TimerAudioService();

  @override
  void initState() {
    super.initState();
    _initAsyncState();
  }

  Future<void> _initAsyncState() async {
    final gemini = ref.read(geminiNutritionProvider);
    final key = await gemini.getApiKey();
    final backup = ref.read(backupServiceProvider);
    await backup.initializeGoogleSignIn();
    if (!mounted) return;
    setState(() {
      _hasSavedApiKey = key != null && key.isNotEmpty;
      if (_hasSavedApiKey) _apiKeyCtrl.text = key!;
      _googleEmail = backup.currentUser?.email;
    });
  }

  @override
  void dispose() {
    _calCtrl.dispose();
    _proteinCtrl.dispose();
    _carbsCtrl.dispose();
    _fatCtrl.dispose();
    _goalWeightCtrl.dispose();
    _targetPaceCtrl.dispose();
    _apiKeyCtrl.dispose();
    _voicePreview.dispose();
    super.dispose();
  }

  void _populateFields(AppSettings s) {
    if (_loadedFields) return;
    _loadedFields = true;
    _calCtrl.text = s.dailyCalories.toString();
    _proteinCtrl.text = s.dailyProtein.round().toString();
    _carbsCtrl.text = s.dailyCarbs.round().toString();
    _fatCtrl.text = s.dailyFat.round().toString();
    if (s.goalWeightKg != null) {
      final displayed = s.weightUnit == WeightUnit.lbs
          ? s.goalWeightKg! * 2.2046226218
          : s.goalWeightKg!;
      _goalWeightCtrl.text = displayed.toStringAsFixed(1);
    }
    final paceDisplayed = s.weightUnit == WeightUnit.lbs
        ? s.targetWeeklyLossKg * 2.2046226218
        : s.targetWeeklyLossKg;
    _targetPaceCtrl.text = paceDisplayed.toStringAsFixed(1);
  }

  void _showSnack(String msg, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: isError ? Theme.of(context).colorScheme.error : null,
      ),
    );
  }

  Future<void> _saveGoals(AppSettings current) async {
    final cals = int.tryParse(_calCtrl.text.trim()) ?? current.dailyCalories;
    final protein = double.tryParse(_proteinCtrl.text.trim()) ?? current.dailyProtein;
    final carbs = double.tryParse(_carbsCtrl.text.trim()) ?? current.dailyCarbs;
    final fat = double.tryParse(_fatCtrl.text.trim()) ?? current.dailyFat;
    final goalRaw = double.tryParse(_goalWeightCtrl.text.trim());
    final goalKg = goalRaw != null
        ? WeightLog.toKg(goalRaw, current.weightUnit)
        : null;
    final paceRaw = double.tryParse(_targetPaceCtrl.text.trim());
    final paceKg = paceRaw != null && paceRaw > 0
        ? WeightLog.toKg(paceRaw, current.weightUnit).clamp(0.1, 5.0)
        : current.targetWeeklyLossKg;

    await ref.read(settingsProvider.notifier).updateSettings(
          current.copyWith(
            dailyCalories: cals.clamp(500, 15000),
            dailyProtein: protein.clamp(10, 1000),
            dailyCarbs: carbs.clamp(0, 1500),
            dailyFat: fat.clamp(10, 500),
            goalWeightKg: goalKg,
            clearGoalWeight: goalKg == null,
            targetWeeklyLossKg: paceKg,
          ),
        );
    _showSnack('Daily targets saved');
  }

  Future<void> _updateWeighInReminder(AppSettings next) async {
    final svc = ref.read(weighInReminderServiceProvider);
    if (next.weighInReminderEnabled) {
      final permitted = await svc.requestPermissionIfNeeded();
      if (!permitted) {
        _showSnack(
          'Notification permission denied. Enable it in Android Settings to receive weekly reminders.',
          isError: true,
        );
        return;
      }
    }
    await ref.read(settingsProvider.notifier).updateSettings(next);
    await svc.syncSchedule(next);
    if (next.weighInReminderEnabled) {
      final dayName =
          WeighInReminderService.weekdayLabels[next.weighInReminderWeekday] ??
              'Sunday';
      final t = TimeOfDay(
        hour: next.weighInReminderHour,
        minute: next.weighInReminderMinute,
      );
      if (mounted) {
        _showSnack('Weekly weigh-in reminder set for $dayName at ${t.format(context)}');
      }
    } else {
      _showSnack('Weekly weigh-in reminder disabled');
    }
  }

  Future<void> _saveApiKey() async {
    final gemini = ref.read(geminiNutritionProvider);
    final raw = _apiKeyCtrl.text.trim();
    await gemini.saveApiKey(raw);
    if (!mounted) return;
    setState(() => _hasSavedApiKey = raw.isNotEmpty);
    _showSnack(
      raw.isNotEmpty
          ? 'Gemini API key saved securely on-device'
          : 'Gemini API key cleared',
    );
  }

  Future<void> _signInGoogle() async {
    setState(() => _busyBackup = true);
    try {
      final backup = ref.read(backupServiceProvider);
      final account = await backup.signInGoogle();
      if (!mounted) return;
      setState(() => _googleEmail = account?.email);
      _showSnack('Signed in as ${account?.email ?? "Google user"}');
    } catch (e) {
      _showSnack(
        'Google Sign-In failed. Ensure Android OAuth Client ID is configured in Google Cloud Console. ($e)',
        isError: true,
      );
    } finally {
      if (mounted) setState(() => _busyBackup = false);
    }
  }

  Future<void> _signOutGoogle() async {
    final backup = ref.read(backupServiceProvider);
    await backup.signOutGoogle();
    if (!mounted) return;
    setState(() => _googleEmail = null);
    _showSnack('Signed out of Google Drive');
  }

  Future<void> _backupToDrive() async {
    setState(() => _busyBackup = true);
    try {
      final backup = ref.read(backupServiceProvider);
      final entry = await backup.backupToGoogleDrive();
      ref.invalidate(settingsProvider);
      _showSnack('Backed up to "${BackupService.driveFolderName}/${entry.name}"');
    } catch (e) {
      _showSnack('Google Drive backup failed: $e', isError: true);
    } finally {
      if (mounted) setState(() => _busyBackup = false);
    }
  }

  Future<void> _restoreFromDrive() async {
    setState(() => _busyBackup = true);
    try {
      final backup = ref.read(backupServiceProvider);
      final entries = await backup.listDriveBackups();
      if (!mounted) return;
      setState(() => _busyBackup = false);

      if (entries.isEmpty) {
        _showSnack('No backups found in "${BackupService.driveFolderName}" yet.');
        return;
      }

      final chosen = await showModalBottomSheet<DriveBackupEntry>(
        context: context,
        showDragHandle: true,
        builder: (ctx) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
                child: Text(
                  'Choose a Drive Backup to Restore',
                  style: Theme.of(ctx)
                      .textTheme
                      .titleMedium
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
              ),
              Flexible(
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: entries.length,
                  itemBuilder: (_, idx) {
                    final e = entries[idx];
                    final kb = (e.sizeBytes / 1024).toStringAsFixed(1);
                    return ListTile(
                      leading: const Icon(Icons.restore_rounded),
                      title: Text(e.name),
                      subtitle: Text(
                        '${e.modifiedTime != null ? VitalFormatters.dateTimeShort(e.modifiedTime!) : "Unknown date"} • $kb KB',
                      ),
                      onTap: () => Navigator.pop(ctx, e),
                    );
                  },
                ),
              ),
              const SizedBox(height: 12),
            ],
          ),
        ),
      );
      if (chosen == null || !mounted) return;

      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Restore this backup?'),
          content: Text(
            'This replaces your current local data with "${chosen.name}". '
            'A local safety copy of your current database will be saved first.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Restore'),
            ),
          ],
        ),
      );
      if (confirmed != true) return;

      setState(() => _busyBackup = true);
      await backup.restoreFromDriveBackup(chosen.fileId);
      invalidateAllAppProviders(ref);
      _loadedFields = false;
      _showSnack('Restored successfully from Google Drive');
    } catch (e) {
      _showSnack('Restore failed: $e', isError: true);
    } finally {
      if (mounted) setState(() => _busyBackup = false);
    }
  }

  Future<void> _exportLocal() async {
    setState(() => _busyBackup = true);
    try {
      final backup = ref.read(backupServiceProvider);
      final file = await backup.exportAndShareLocalBackup();
      _showSnack('Exported local backup: ${file.uri.pathSegments.last}');
    } catch (e) {
      _showSnack('Local export failed: $e', isError: true);
    } finally {
      if (mounted) setState(() => _busyBackup = false);
    }
  }

  Future<void> _importLocal() async {
    setState(() => _busyBackup = true);
    try {
      final backup = ref.read(backupServiceProvider);
      final restored = await backup.importFromLocalFile();
      if (restored) {
        invalidateAllAppProviders(ref);
        _loadedFields = false;
        _showSnack('Restored from local backup file');
      }
    } catch (e) {
      _showSnack('Local import failed: $e', isError: true);
    } finally {
      if (mounted) setState(() => _busyBackup = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final settings = ref.watch(settingsProvider).valueOrNull ?? const AppSettings();
    _populateFields(settings);

    return Scaffold(
      appBar: AppBar(title: const Text('Settings & Backup')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 36),
        children: [
          // ---- Theme & Units ----
          _SectionTitle('Appearance & Preferences'),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Theme', style: theme.textTheme.labelLarge),
                  const SizedBox(height: 8),
                  SegmentedButton<ThemeMode>(
                    segments: const [
                      ButtonSegment(
                        value: ThemeMode.system,
                        label: Text('System'),
                        icon: Icon(Icons.brightness_auto_rounded, size: 18),
                      ),
                      ButtonSegment(
                        value: ThemeMode.light,
                        label: Text('Light'),
                        icon: Icon(Icons.light_mode_rounded, size: 18),
                      ),
                      ButtonSegment(
                        value: ThemeMode.dark,
                        label: Text('Dark'),
                        icon: Icon(Icons.dark_mode_rounded, size: 18),
                      ),
                    ],
                    selected: {settings.themeMode},
                    onSelectionChanged: (sel) {
                      ref.read(settingsProvider.notifier).updateSettings(
                            settings.copyWith(themeMode: sel.first),
                          );
                    },
                  ),
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('Weight Unit', style: theme.textTheme.labelLarge),
                      SegmentedButton<WeightUnit>(
                        segments: const [
                          ButtonSegment(value: WeightUnit.kg, label: Text('kg')),
                          ButtonSegment(value: WeightUnit.lbs, label: Text('lbs')),
                        ],
                        selected: {settings.weightUnit},
                        onSelectionChanged: (sel) {
                          final nextUnit = sel.first;
                          if (settings.goalWeightKg != null) {
                            final displayed = nextUnit == WeightUnit.lbs
                                ? settings.goalWeightKg! * 2.2046226218
                                : settings.goalWeightKg!;
                            _goalWeightCtrl.text = displayed.toStringAsFixed(1);
                          }
                          final paceDisplayed = nextUnit == WeightUnit.lbs
                              ? settings.targetWeeklyLossKg * 2.2046226218
                              : settings.targetWeeklyLossKg;
                          _targetPaceCtrl.text =
                              paceDisplayed.toStringAsFixed(1);
                          ref.read(settingsProvider.notifier).updateSettings(
                                settings.copyWith(weightUnit: nextUnit),
                              );
                        },
                      ),
                    ],
                  ),
                  const Divider(height: 24),
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Interval Timer Sound Cues'),
                    subtitle: const Text('3-2-1 countdown beeps & phase chimes'),
                    value: settings.soundCuesEnabled,
                    onChanged: (v) => ref
                        .read(settingsProvider.notifier)
                        .updateSettings(settings.copyWith(soundCuesEnabled: v)),
                  ),
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Voice Exercise Announcements (TTS)'),
                    subtitle: const Text('Speaks each exercise name & rest cues'),
                    value: settings.ttsEnabled,
                    onChanged: (v) => ref
                        .read(settingsProvider.notifier)
                        .updateSettings(settings.copyWith(ttsEnabled: v)),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          initialValue: TimerAudioService
                                  .supportedVoiceLocales
                                  .containsKey(settings.ttsLocale)
                              ? settings.ttsLocale
                              : 'en-IN',
                          decoration: const InputDecoration(
                            labelText: 'Voice Accent',
                          ),
                          items: TimerAudioService
                              .supportedVoiceLocales.entries
                              .map(
                                (e) => DropdownMenuItem(
                                  value: e.key,
                                  child: Text(e.value),
                                ),
                              )
                              .toList(),
                          onChanged: (val) {
                            if (val != null) {
                              ref
                                  .read(settingsProvider.notifier)
                                  .updateSettings(
                                    settings.copyWith(ttsLocale: val),
                                  );
                            }
                          },
                        ),
                      ),
                      const SizedBox(width: 10),
                      FilledButton.tonalIcon(
                        onPressed: () async {
                          await _voicePreview.speakText(
                            'Get ready. Next exercise: Push-Ups.',
                            locale: settings.ttsLocale,
                          );
                        },
                        icon: const Icon(Icons.volume_up_rounded, size: 18),
                        label: const Text('Test'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 18),

          // ---- Daily Targets ----
          _SectionTitle('Daily Macro & Weight Targets'),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _calCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'Calories (kcal)',
                          ),
                          onChanged: (_) => setState(() {}),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextField(
                          controller: _goalWeightCtrl,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          decoration: InputDecoration(
                            labelText: 'Goal Weight (${settings.weightUnit.name})',
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _proteinCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(labelText: 'Protein (g)'),
                          onChanged: (_) => setState(() {}),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: _carbsCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(labelText: 'Carbs (g)'),
                          onChanged: (_) => setState(() {}),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: _fatCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(labelText: 'Fat (g)'),
                          onChanged: (_) => setState(() {}),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Builder(
                    builder: (ctx) {
                      final calGoal =
                          int.tryParse(_calCtrl.text.trim()) ??
                              settings.dailyCalories;
                      final p =
                          double.tryParse(_proteinCtrl.text.trim()) ??
                              settings.dailyProtein;
                      final c =
                          double.tryParse(_carbsCtrl.text.trim()) ??
                              settings.dailyCarbs;
                      final f =
                          double.tryParse(_fatCtrl.text.trim()) ??
                              settings.dailyFat;
                      final macroKcal = (p * 4 + c * 4 + f * 9).round();
                      final diff = macroKcal - calGoal;
                      final aligned = diff.abs() <= 25;
                      final suggestedFat =
                          (((calGoal - (p * 4) - (c * 4)) / 9).round())
                              .clamp(0, 500);
                      final statusColor =
                          aligned ? VitalColors.phaseWork : VitalColors.carbs;

                      return Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: statusColor.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              aligned
                                  ? Icons.check_circle_outline_rounded
                                  : Icons.info_outline_rounded,
                              size: 16,
                              color: statusColor,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                aligned
                                    ? 'Macros = $macroKcal kcal (matches target)'
                                    : 'Macros = $macroKcal kcal (${diff.abs()} kcal ${diff < 0 ? "under" : "over"})',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: statusColor,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            if (!aligned)
                              TextButton(
                                style: TextButton.styleFrom(
                                  visualDensity: VisualDensity.compact,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                  ),
                                ),
                                onPressed: () {
                                  setState(() {
                                    _fatCtrl.text = suggestedFat.toString();
                                  });
                                },
                                child: Text('Set Fat ${suggestedFat}g'),
                              ),
                          ],
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _targetPaceCtrl,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          decoration: InputDecoration(
                            labelText:
                                'Target Loss (${settings.weightUnit.name}/wk)',
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () async {
                            final picked = await showDatePicker(
                              context: context,
                              initialDate:
                                  settings.weightPaceStartDate ?? DateTime.now(),
                              firstDate: DateTime(2020),
                              lastDate: DateTime.now(),
                            );
                            if (picked != null) {
                              await ref
                                  .read(settingsProvider.notifier)
                                  .updateSettings(
                                    settings.copyWith(
                                      weightPaceStartDate: picked,
                                    ),
                                  );
                            }
                          },
                          icon: const Icon(Icons.event_rounded, size: 16),
                          label: Text(
                            settings.weightPaceStartDate != null
                                ? 'Start: ${DateFormat('MMM d').format(settings.weightPaceStartDate!)}'
                                : 'Pace Start Date',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (settings.weightPaceStartDate != null)
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton(
                        onPressed: () => ref
                            .read(settingsProvider.notifier)
                            .updateSettings(
                              settings.copyWith(clearWeightPaceStartDate: true),
                            ),
                        child: const Text('Reset Pace Start Date'),
                      ),
                    ),
                  const SizedBox(height: 14),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: () => _saveGoals(settings),
                      child: const Text('Save Targets'),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 18),

          // ---- Notifications & Reminders ----
          _SectionTitle('Notifications & Reminders'),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Weekly Weigh-In Reminder'),
                    subtitle: const Text(
                      'Remind me once a week to log my weigh-in',
                    ),
                    value: settings.weighInReminderEnabled,
                    onChanged: (v) => _updateWeighInReminder(
                      settings.copyWith(weighInReminderEnabled: v),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<int>(
                          initialValue: settings.weighInReminderWeekday,
                          decoration: const InputDecoration(labelText: 'Day'),
                          items: WeighInReminderService.weekdayLabels.entries
                              .map(
                                (e) => DropdownMenuItem(
                                  value: e.key,
                                  child: Text(e.value),
                                ),
                              )
                              .toList(),
                          onChanged: (val) {
                            if (val != null) {
                              _updateWeighInReminder(
                                settings.copyWith(weighInReminderWeekday: val),
                              );
                            }
                          },
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () async {
                            final picked = await showTimePicker(
                              context: context,
                              initialTime: TimeOfDay(
                                hour: settings.weighInReminderHour,
                                minute: settings.weighInReminderMinute,
                              ),
                            );
                            if (picked != null) {
                              await _updateWeighInReminder(
                                settings.copyWith(
                                  weighInReminderHour: picked.hour,
                                  weighInReminderMinute: picked.minute,
                                ),
                              );
                            }
                          },
                          icon: const Icon(Icons.access_time_rounded, size: 18),
                          label: Text(
                            TimeOfDay(
                              hour: settings.weighInReminderHour,
                              minute: settings.weighInReminderMinute,
                            ).format(context),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const Divider(height: 28),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Meds & Supplements Reminders',
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      TextButton.icon(
                        onPressed: () => showMedItemEditorSheet(context, ref),
                        icon: const Icon(Icons.add_rounded, size: 18),
                        label: const Text('Add'),
                      ),
                    ],
                  ),
                  Builder(
                    builder: (ctx) {
                      final medItems = ref.watch(medItemsProvider).valueOrNull ??
                          const <MedItem>[];
                      if (medItems.isEmpty) {
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Text(
                            'Add medications or supplements here or in Tracking -> Meds to set per-item reminders.',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        );
                      }
                      return Column(
                        children: medItems.map((item) {
                          final timeLabel = TimeOfDay(
                            hour: item.reminderHour,
                            minute: item.reminderMinute,
                          ).format(ctx);
                          final schedLabel = item.cadence == MedCadence.weekly
                              ? '${WeighInReminderService.weekdayLabels[item.reminderWeekday] ?? "Sunday"} • $timeLabel'
                              : 'Daily • $timeLabel';
                          return SwitchListTile.adaptive(
                            contentPadding: EdgeInsets.zero,
                            title: Text(
                              item.dosage.isNotEmpty
                                  ? '${item.name} (${item.dosage})'
                                  : item.name,
                            ),
                            subtitle: InkWell(
                              onTap: () => showMedItemEditorSheet(
                                context,
                                ref,
                                existing: item,
                              ),
                              child: Text(
                                item.reminderEnabled
                                    ? '$schedLabel (tap to edit)'
                                    : 'Off • Tap to configure schedule',
                              ),
                            ),
                            value: item.reminderEnabled,
                            onChanged: (v) async {
                              if (v) {
                                final permitted = await ref
                                    .read(weighInReminderServiceProvider)
                                    .requestPermissionIfNeeded();
                                if (!permitted) {
                                  _showSnack(
                                    'Notification permission denied. Enable it in Android Settings.',
                                    isError: true,
                                  );
                                  return;
                                }
                              }
                              await ref.read(medItemsProvider.notifier).saveItem(
                                    item.copyWith(reminderEnabled: v),
                                  );
                              _showSnack(
                                v
                                    ? 'Reminder enabled for ${item.name}'
                                    : 'Reminder turned off for ${item.name}',
                              );
                            },
                          );
                        }).toList(),
                      );
                    },
                  ),
                  const SizedBox(height: 6),
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton.icon(
                      onPressed: () async {
                        try {
                          await ref
                              .read(weighInReminderServiceProvider)
                              .sendTestNotification();
                          _showSnack('Test notification sent');
                        } catch (e) {
                          _showSnack(
                            e.toString().replaceFirst('Bad state: ', ''),
                            isError: true,
                          );
                        }
                      },
                      icon: const Icon(Icons.notifications_active_outlined,
                          size: 18),
                      label: const Text('Send Test'),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 18),

          // ---- AI Nutrition Assistant ----
          _SectionTitle('AI Nutrition Assistant (Optional)'),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Enter your own Google AI Studio Gemini API key to estimate calories & macros from meal descriptions, meal photos, or Nutrition Facts labels when online. Stored encrypted on-device and never uploaded to Drive backups.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _apiKeyCtrl,
                    obscureText: _obscureApiKey,
                    decoration: InputDecoration(
                      labelText: 'Gemini API Key',
                      hintText: 'AIza...',
                      suffixIcon: IconButton(
                        icon: Icon(
                          _obscureApiKey
                              ? Icons.visibility_outlined
                              : Icons.visibility_off_outlined,
                        ),
                        onPressed: () =>
                            setState(() => _obscureApiKey = !_obscureApiKey),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    initialValue: GeminiNutritionService.supportedModels
                            .contains(settings.geminiModel)
                        ? settings.geminiModel
                        : GeminiNutritionService.defaultModel,
                    decoration: const InputDecoration(labelText: 'Gemini Model'),
                    items: GeminiNutritionService.supportedModels
                        .map(
                          (m) => DropdownMenuItem(value: m, child: Text(m)),
                        )
                        .toList(),
                    onChanged: (val) {
                      if (val != null) {
                        ref.read(settingsProvider.notifier).updateSettings(
                              settings.copyWith(geminiModel: val),
                            );
                      }
                    },
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: _saveApiKey,
                          icon: const Icon(Icons.key_rounded, size: 18),
                          label: Text(_hasSavedApiKey ? 'Update Key' : 'Save Key'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 18),

          // ---- Backup & Restore (Google Drive + Local) ----
          _SectionTitle('Google Drive & Local Backup'),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.add_to_drive_rounded, color: scheme.primary),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _googleEmail ?? 'Not connected to Google Drive',
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              'Folder: "${BackupService.driveFolderName}" (drive.file scope)',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (_googleEmail == null)
                        FilledButton.tonal(
                          onPressed: _busyBackup ? null : _signInGoogle,
                          child: const Text('Sign In'),
                        )
                      else
                        TextButton(
                          onPressed: _busyBackup ? null : _signOutGoogle,
                          child: const Text('Sign Out'),
                        ),
                    ],
                  ),
                  if (settings.lastBackupAt != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      'Last Drive backup: ${VitalFormatters.dateTimeShort(settings.lastBackupAt!)}',
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: scheme.primary,
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: (_busyBackup || _googleEmail == null)
                              ? null
                              : _backupToDrive,
                          icon: const Icon(Icons.cloud_upload_rounded, size: 18),
                          label: const Text('Backup Now'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: (_busyBackup || _googleEmail == null)
                              ? null
                              : _restoreFromDrive,
                          icon: const Icon(Icons.cloud_download_rounded, size: 18),
                          label: const Text('Restore'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Daily Auto-Backup'),
                    subtitle: const Text(
                      'Automatically uploads a Drive snapshot once every 24h when signed in',
                    ),
                    value: settings.autoBackupWifi,
                    onChanged: _googleEmail == null
                        ? null
                        : (v) async {
                            await ref
                                .read(settingsProvider.notifier)
                                .updateSettings(
                                  settings.copyWith(autoBackupWifi: v),
                                );
                            if (v) {
                              await ref
                                  .read(backupServiceProvider)
                                  .maybeRunDailyAutoBackup();
                              ref.invalidate(settingsProvider);
                            }
                          },
                  ),
                  const Divider(height: 24),
                  Text(
                    'Local File Export / Import (100% Offline)',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Exports all raw food logs, fasts, workouts, and weight entries as a portable JSON file.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _busyBackup ? null : _exportLocal,
                          icon: const Icon(Icons.ios_share_rounded, size: 18),
                          label: const Text('Export JSON'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _busyBackup ? null : _importLocal,
                          icon: const Icon(Icons.file_open_outlined, size: 18),
                          label: const Text('Import JSON'),
                        ),
                      ),
                    ],
                  ),
                  if (_busyBackup) ...[
                    const SizedBox(height: 12),
                    const LinearProgressIndicator(),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),
          Center(
            child: Text(
              'Big Boy v1.5.3 • Made by Big Boy',
              style: theme.textTheme.labelSmall?.copyWith(
                color: scheme.onSurfaceVariant.withValues(alpha: 0.75),
                letterSpacing: 0.4,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  final String text;
  const _SectionTitle(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 8),
      child: Text(
        text,
        style: Theme.of(context).textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
              color: Theme.of(context).colorScheme.primary,
            ),
      ),
    );
  }
}
