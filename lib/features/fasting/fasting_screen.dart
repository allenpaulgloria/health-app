import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../data/models/models.dart';
import '../../providers/app_providers.dart';

class FastingScreen extends ConsumerStatefulWidget {
  const FastingScreen({super.key});

  @override
  ConsumerState<FastingScreen> createState() => _FastingScreenState();
}

class _FastingScreenState extends ConsumerState<FastingScreen> {
  static const List<({String label, double hours})> _presets = [
    (label: '16:8', hours: 16),
    (label: '18:6', hours: 18),
    (label: '20:4', hours: 20),
    (label: 'OMAD', hours: 23),
    (label: '24h', hours: 24),
  ];

  Timer? _ticker;
  DateTime _now = DateTime.now();

  @override
  void initState() {
    super.initState();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _now = DateTime.now());
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  Future<void> _pickCustomHours(AppSettings settings, FastSession? active) async {
    final ctrl = TextEditingController(
      text: (active?.targetHours ?? settings.defaultFastHours).toStringAsFixed(0),
    );
    final chosen = await showDialog<double>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Custom Fast Goal (hours)'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(
            labelText: 'Target Hours',
            hintText: 'e.g. 14 or 36',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              final val = double.tryParse(ctrl.text.trim());
              if (val != null && val >= 1 && val <= 168) {
                Navigator.pop(ctx, val);
              }
            },
            child: const Text('Apply'),
          ),
        ],
      ),
    );
    if (chosen == null) return;
    await ref
        .read(settingsProvider.notifier)
        .updateSettings(settings.copyWith(defaultFastHours: chosen));
    if (active != null) {
      await ref
          .read(fastSessionsProvider.notifier)
          .updateSession(active.copyWith(targetHours: chosen));
    }
  }

  Future<void> _editFastSheet(FastSession session) async {
    DateTime start = session.startTime;
    DateTime? end = session.endTime;
    double targetHours = session.targetHours;
    final noteCtrl = TextEditingController(text: session.note);

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          Future<DateTime?> pickDateTime(DateTime initial) async {
            final d = await showDatePicker(
              context: ctx,
              initialDate: initial,
              firstDate: DateTime(2020),
              lastDate: DateTime.now().add(const Duration(days: 1)),
            );
            if (d == null || !ctx.mounted) return null;
            final t = await showTimePicker(
              context: ctx,
              initialTime: TimeOfDay.fromDateTime(initial),
            );
            if (t == null) return null;
            return DateTime(d.year, d.month, d.day, t.hour, t.minute);
          }

          return Padding(
            padding: EdgeInsets.fromLTRB(
              20,
              4,
              20,
              MediaQuery.of(ctx).viewInsets.bottom + 24,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  session.isActive ? 'Edit Active Fast' : 'Edit Past Fast',
                  style: Theme.of(ctx)
                      .textTheme
                      .titleLarge
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 16),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.play_arrow_rounded),
                  title: const Text('Start Time'),
                  subtitle: Text(VitalFormatters.dateTimeShort(start)),
                  trailing: const Icon(Icons.edit_outlined, size: 18),
                  onTap: () async {
                    final picked = await pickDateTime(start);
                    if (picked != null) {
                      setModalState(() => start = picked);
                    }
                  },
                ),
                if (end != null)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.stop_rounded),
                    title: const Text('End Time'),
                    subtitle: Text(VitalFormatters.dateTimeShort(end!)),
                    trailing: const Icon(Icons.edit_outlined, size: 18),
                    onTap: () async {
                      final picked = await pickDateTime(end!);
                      if (picked != null && picked.isAfter(start)) {
                        setModalState(() => end = picked);
                      }
                    },
                  ),
                const SizedBox(height: 8),
                Text(
                  'Target Goal: ${targetHours.toStringAsFixed(0)} hours',
                  style: Theme.of(ctx).textTheme.labelLarge,
                ),
                Slider(
                  value: targetHours.clamp(8, 48),
                  min: 8,
                  max: 48,
                  divisions: 40,
                  label: '${targetHours.toStringAsFixed(0)}h',
                  onChanged: (v) => setModalState(() => targetHours = v),
                ),
                TextField(
                  controller: noteCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Note (optional)',
                    hintText: 'How did you feel?',
                  ),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: () async {
                      await ref.read(fastSessionsProvider.notifier).updateSession(
                            session.copyWith(
                              startTime: start,
                              endTime: end,
                              targetHours: targetHours,
                              note: noteCtrl.text.trim(),
                            ),
                          );
                      if (ctx.mounted) Navigator.pop(ctx);
                    },
                    child: const Text('Save Changes'),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final settings = ref.watch(settingsProvider).valueOrNull ?? const AppSettings();
    final sessions = ref.watch(fastSessionsProvider).valueOrNull ?? const <FastSession>[];
    final activeFast = ref.watch(activeFastProvider);
    final completed = sessions.where((s) => !s.isActive).toList();
    final stats = FastingStats.compute(sessions);

    final selectedHours = activeFast?.targetHours ?? settings.defaultFastHours;
    final elapsed = activeFast?.elapsedAt(_now) ?? Duration.zero;
    final progress = activeFast?.progressAt(_now) ?? 0.0;
    final reachedGoal = activeFast?.reachedGoalAt(_now) ?? false;
    final remaining = activeFast != null
        ? (activeFast.targetDuration - elapsed)
        : Duration(hours: selectedHours.round());

    return Scaffold(
      appBar: AppBar(
        title: const Text('Fasting'),
        actions: [
          if (activeFast != null)
            TextButton.icon(
              onPressed: () => _editFastSheet(activeFast),
              icon: const Icon(Icons.edit_outlined, size: 18),
              label: const Text('Edit Start'),
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 36),
        children: [
          // ---- Protocol Selector ----
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                ..._presets.map((p) {
                  final selected = (selectedHours - p.hours).abs() < 0.1;
                  return Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(p.label),
                      selected: selected,
                      onSelected: (_) async {
                        await ref.read(settingsProvider.notifier).updateSettings(
                              settings.copyWith(defaultFastHours: p.hours),
                            );
                        if (activeFast != null) {
                          await ref
                              .read(fastSessionsProvider.notifier)
                              .updateSession(
                                activeFast.copyWith(targetHours: p.hours),
                              );
                        }
                      },
                    ),
                  );
                }),
                ActionChip(
                  avatar: const Icon(Icons.tune_rounded, size: 16),
                  label: Text(
                    _presets.any((p) => (selectedHours - p.hours).abs() < 0.1)
                        ? 'Custom'
                        : '${selectedHours.toStringAsFixed(0)}h',
                  ),
                  onPressed: () => _pickCustomHours(settings, activeFast),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // ---- Main Timer Card ----
          Card(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
              child: Column(
                children: [
                  SizedBox(
                    width: 224,
                    height: 224,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        SizedBox(
                          width: 224,
                          height: 224,
                          child: CircularProgressIndicator(
                            value: activeFast != null ? progress : 0,
                            strokeWidth: 14,
                            strokeCap: StrokeCap.round,
                            backgroundColor: scheme.surfaceContainerHighest,
                            valueColor: AlwaysStoppedAnimation(
                              reachedGoal
                                  ? VitalColors.phaseWork
                                  : VitalColors.fasting,
                            ),
                          ),
                        ),
                        Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              activeFast == null
                                  ? 'READY TO FAST'
                                  : (reachedGoal ? 'GOAL REACHED' : 'ELAPSED'),
                              style: theme.textTheme.labelMedium?.copyWith(
                                letterSpacing: 1.1,
                                fontWeight: FontWeight.w700,
                                color: reachedGoal
                                    ? VitalColors.phaseWork
                                    : scheme.onSurfaceVariant,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              activeFast != null
                                  ? VitalFormatters.hms(elapsed)
                                  : '${selectedHours.toStringAsFixed(0)}:00:00',
                              style: theme.textTheme.headlineLarge?.copyWith(
                                fontWeight: FontWeight.w800,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                            const SizedBox(height: 6),
                            if (activeFast != null)
                              Text(
                                reachedGoal
                                    ? '+${VitalFormatters.hms(elapsed - activeFast.targetDuration)} bonus'
                                    : '${VitalFormatters.hms(remaining)} left',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: scheme.onSurfaceVariant,
                                ),
                              )
                            else
                              Text(
                                '${selectedHours.toStringAsFixed(0)}h target',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  if (activeFast != null) ...[
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: [
                        _TimeBadge(
                          label: 'Started',
                          value: DateFormat('MMM d, h:mm a')
                              .format(activeFast.startTime),
                        ),
                        _TimeBadge(
                          label: 'Goal Time',
                          value: DateFormat('MMM d, h:mm a')
                              .format(activeFast.targetEndTime),
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: reachedGoal
                              ? VitalColors.phaseWork
                              : scheme.error,
                          foregroundColor: Colors.white,
                        ),
                        onPressed: () => ref
                            .read(fastSessionsProvider.notifier)
                            .endActiveFast(),
                        icon: const Icon(Icons.stop_circle_outlined),
                        label: Text(
                          reachedGoal ? 'Complete Fast' : 'End Fast Now',
                        ),
                      ),
                    ),
                  ] else
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        onPressed: () => ref
                            .read(fastSessionsProvider.notifier)
                            .startFast(targetHours: selectedHours),
                        icon: const Icon(Icons.play_arrow_rounded),
                        label: Text(
                          'Start ${selectedHours.toStringAsFixed(0)}h Fast',
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),

          // ---- Stats Row ----
          Row(
            children: [
              Expanded(
                child: _FastStatCard(
                  label: 'Streak',
                  value: '${stats.currentStreak}',
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _FastStatCard(
                  label: 'Average',
                  value: stats.completedCount > 0
                      ? VitalFormatters.compactDuration(
                          stats.averageDuration.inSeconds,
                        )
                      : '—',
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _FastStatCard(
                  label: 'Longest',
                  value: stats.completedCount > 0
                      ? VitalFormatters.compactDuration(
                          stats.longestDuration.inSeconds,
                        )
                      : '—',
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),

          // ---- Completed Fasts History ----
          Text(
            'Fasting History (${completed.length})',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 10),
          if (completed.isEmpty)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Center(
                  child: Text(
                    'Completed fasts will appear here.',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
            )
          else
            Card(
              child: ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: completed.length,
                separatorBuilder: (_, _) => const Divider(height: 1),
                itemBuilder: (context, idx) {
                  final s = completed[idx];
                  final dur = s.elapsedAt(s.endTime!);
                  final met = dur >= s.targetDuration;
                  return ListTile(
                    onTap: () => _editFastSheet(s),
                    leading: CircleAvatar(
                      backgroundColor: (met
                              ? VitalColors.phaseWork
                              : scheme.surfaceContainerHighest)
                          .withValues(alpha: 0.2),
                      child: Icon(
                        met ? Icons.check_rounded : Icons.hourglass_bottom,
                        color: met
                            ? VitalColors.phaseWork
                            : scheme.onSurfaceVariant,
                        size: 20,
                      ),
                    ),
                    title: Text(
                      '${VitalFormatters.compactDuration(dur.inSeconds)} / ${s.targetHours.toStringAsFixed(0)}h goal',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    subtitle: Text(
                      '${VitalFormatters.dateTimeShort(s.startTime)} → ${DateFormat('h:mm a').format(s.endTime!)}',
                    ),
                    trailing: IconButton(
                      icon: const Icon(Icons.delete_outline_rounded, size: 20),
                      onPressed: () {
                        if (s.id != null) {
                          ref
                              .read(fastSessionsProvider.notifier)
                              .deleteSession(s.id!);
                        }
                      },
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}

class _TimeBadge extends StatelessWidget {
  final String label;
  final String value;

  const _TimeBadge({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      children: [
        Text(
          label,
          style: theme.textTheme.labelSmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: theme.textTheme.labelLarge?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }
}

class _FastStatCard extends StatelessWidget {
  final String label;
  final String value;

  const _FastStatCard({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
        child: Column(
          children: [
            Text(
              value,
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
