import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../data/models/models.dart';
import '../../providers/app_providers.dart';
import 'workout_editor_screen.dart';
import 'workout_player_screen.dart';

class TimerScreen extends ConsumerWidget {
  const TimerScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final workouts = ref.watch(workoutsProvider).valueOrNull ?? const <WorkoutPlan>[];
    final logs = ref.watch(workoutLogsProvider).valueOrNull ?? const <WorkoutLog>[];

    return Scaffold(
      appBar: AppBar(title: const Text('Interval Workouts')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () {
          Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => const WorkoutEditorScreen(),
            ),
          );
        },
        icon: const Icon(Icons.add_rounded),
        label: const Text('New Workout'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
        children: [
          if (workouts.isEmpty)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  children: [
                    Icon(
                      Icons.fitness_center_rounded,
                      size: 42,
                      color: scheme.onSurfaceVariant,
                    ),
                    const SizedBox(height: 10),
                    const Text(
                      'No workouts yet. Tap "New Workout" to build an ordered routine with prep time, named exercises, and cooldown.',
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
            )
          else
            ...workouts.map((plan) {
              return Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Card(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(18),
                    onTap: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => WorkoutEditorScreen(existing: plan),
                        ),
                      );
                    },
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  plan.name,
                                  style: theme.textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              PopupMenuButton<String>(
                                onSelected: (action) async {
                                  if (action == 'edit') {
                                    Navigator.of(context).push(
                                      MaterialPageRoute<void>(
                                        builder: (_) =>
                                            WorkoutEditorScreen(existing: plan),
                                      ),
                                    );
                                  } else if (action == 'duplicate') {
                                    await ref
                                        .read(workoutsProvider.notifier)
                                        .duplicatePlan(plan);
                                  } else if (action == 'delete' &&
                                      plan.id != null) {
                                    await ref
                                        .read(workoutsProvider.notifier)
                                        .deletePlan(plan.id!);
                                  }
                                },
                                itemBuilder: (_) => const [
                                  PopupMenuItem(
                                    value: 'edit',
                                    child: Text('Edit'),
                                  ),
                                  PopupMenuItem(
                                    value: 'duplicate',
                                    child: Text('Duplicate'),
                                  ),
                                  PopupMenuItem(
                                    value: 'delete',
                                    child: Text('Delete'),
                                  ),
                                ],
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            children: [
                              _MetaPill(
                                icon: Icons.schedule_rounded,
                                label: VitalFormatters.compactDuration(
                                  plan.totalDurationSeconds,
                                ),
                              ),
                              _MetaPill(
                                icon: Icons.format_list_numbered_rounded,
                                label: '${plan.exercises.length} exercises',
                              ),
                              if (plan.rounds > 1)
                                _MetaPill(
                                  icon: Icons.repeat_rounded,
                                  label: '${plan.rounds} rounds',
                                ),
                              if (plan.prepSeconds > 0)
                                _MetaPill(
                                  icon: Icons.flag_outlined,
                                  label: 'Prep ${plan.prepSeconds}s',
                                ),
                              if (plan.cooldownSeconds > 0)
                                _MetaPill(
                                  icon: Icons.ac_unit_rounded,
                                  label: 'Cool ${plan.cooldownSeconds}s',
                                ),
                            ],
                          ),
                          if (plan.exercises.isNotEmpty) ...[
                            const SizedBox(height: 10),
                            Text(
                              plan.exercises.map((e) => e.name).join(' → '),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              Expanded(
                                child: FilledButton.icon(
                                  onPressed: plan.exercises.isEmpty
                                      ? null
                                      : () {
                                          Navigator.of(context).push(
                                            MaterialPageRoute<void>(
                                              builder: (_) =>
                                                  WorkoutPlayerScreen(plan: plan),
                                            ),
                                          );
                                        },
                                  icon: const Icon(Icons.play_arrow_rounded),
                                  label: const Text('Start Workout'),
                                ),
                              ),
                              const SizedBox(width: 8),
                              OutlinedButton(
                                onPressed: () {
                                  Navigator.of(context).push(
                                    MaterialPageRoute<void>(
                                      builder: (_) =>
                                          WorkoutEditorScreen(existing: plan),
                                    ),
                                  );
                                },
                                child: const Text('Edit'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            }),
          const SizedBox(height: 16),

          // ---- Workout History ----
          Text(
            'Completed Sessions (${logs.length})',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 10),
          if (logs.isEmpty)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Center(
                  child: Text(
                    'Finish an interval workout to log your session history.',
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
                itemCount: logs.length,
                separatorBuilder: (_, _) => const Divider(height: 1),
                itemBuilder: (context, idx) {
                  final log = logs[idx];
                  return ListTile(
                    leading: CircleAvatar(
                      backgroundColor:
                          VitalColors.phaseWork.withValues(alpha: 0.16),
                      child: const Icon(
                        Icons.check_rounded,
                        color: VitalColors.phaseWork,
                        size: 20,
                      ),
                    ),
                    title: Text(
                      log.workoutName,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    subtitle: Text(
                      '${VitalFormatters.dateTimeShort(log.completedAt)} • ${VitalFormatters.compactDuration(log.totalDurationSeconds)}',
                    ),
                    trailing: IconButton(
                      icon: const Icon(Icons.delete_outline_rounded, size: 20),
                      onPressed: () {
                        if (log.id != null) {
                          ref
                              .read(workoutLogsProvider.notifier)
                              .deleteLog(log.id!);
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

class _MetaPill extends StatelessWidget {
  final IconData icon;
  final String label;

  const _MetaPill({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: scheme.onSurfaceVariant),
          const SizedBox(width: 4),
          Text(
            label,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                  fontWeight: FontWeight.w600,
                ),
          ),
        ],
      ),
    );
  }
}
