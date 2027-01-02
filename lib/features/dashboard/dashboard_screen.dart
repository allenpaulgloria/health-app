import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/weekly_analytics.dart';
import '../../data/models/models.dart';
import '../../providers/app_providers.dart';
import '../settings/settings_screen.dart';
import '../timer/workout_player_screen.dart';
import '../weight/weight_screen.dart';

class DashboardScreen extends ConsumerStatefulWidget {
  const DashboardScreen({super.key});

  @override
  ConsumerState<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends ConsumerState<DashboardScreen> {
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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final settings = ref.watch(settingsProvider).valueOrNull ?? const AppSettings();
    final todayLogs = ref.watch(todayFoodLogsProvider).valueOrNull ?? const [];
    final weeklyFoodLogs =
        ref.watch(weeklyFoodLogsProvider).valueOrNull ?? const [];
    final totals = MacroTotals.fromLogs(todayLogs);
    final activeFast = ref.watch(activeFastProvider);
    final fastSessions =
        ref.watch(fastSessionsProvider).valueOrNull ?? const <FastSession>[];
    final weightLogs = ref.watch(weightLogsProvider).valueOrNull ?? const [];
    final workouts = ref.watch(workoutsProvider).valueOrNull ?? const [];
    final workoutLogs = ref.watch(workoutLogsProvider).valueOrNull ?? const [];

    final latestWeight = weightLogs.isNotEmpty ? weightLogs.first : null;
    final delta7d = WeightAnalytics.deltaOverDays(weightLogs, 7);

    final weeklyDiet = WeeklyDietReport.compute(
      weeklyFoodLogs,
      settings,
      now: _now,
    );
    final weightPace = WeightPaceReport.compute(
      weightLogs,
      targetLossKgPerWeek: settings.targetWeeklyLossKg,
      startDate: settings.weightPaceStartDate,
    );
    final weeklyConsistency = WeeklyConsistencyReport.compute(
      workoutLogs: workoutLogs,
      fastSessions: fastSessions,
      now: _now,
    );

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Image.asset(
                'assets/app_icon.png',
                width: 30,
                height: 30,
                filterQuality: FilterQuality.none,
                errorBuilder: (_, _, _) =>
                    Icon(Icons.favorite_rounded, color: scheme.primary),
              ),
            ),
            const SizedBox(width: 10),
            const Text('Big Boy'),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Settings & Backup',
            icon: const Icon(Icons.settings_outlined),
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const SettingsScreen(),
                ),
              );
            },
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async => invalidateAllAppProviders(ref),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
          children: [
            Text(
              DateFormat('EEEE, MMMM d').format(_now),
              style: theme.textTheme.bodyMedium?.copyWith(
                color: scheme.onSurfaceVariant,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: 14),

            // ---- Nutrition Summary Card ----
            _NutritionSummaryCard(
              totals: totals,
              settings: settings,
              onTap: () => ref.read(selectedTabProvider.notifier).state = 1,
            ),
            const SizedBox(height: 14),

            // ---- Fasting Card ----
            _FastingSummaryCard(
              activeFast: activeFast,
              now: _now,
              defaultFastHours: settings.defaultFastHours,
              onOpenFasting: () =>
                  ref.read(selectedTabProvider.notifier).state = 2,
              onQuickStart: () => ref
                  .read(fastSessionsProvider.notifier)
                  .startFast(targetHours: settings.defaultFastHours),
              onQuickEnd: () =>
                  ref.read(fastSessionsProvider.notifier).endActiveFast(),
            ),
            const SizedBox(height: 14),

            // ---- Weight & Quick Log Card ----
            _WeightSummaryCard(
              latest: latestWeight,
              delta7dKg: delta7d,
              settings: settings,
              onTap: () => ref.read(selectedTabProvider.notifier).state = 4,
              onQuickAdd: () => showWeightEntrySheet(context, ref),
            ),
            const SizedBox(height: 14),

            // ---- Interval Workout Quick Launch Card ----
            _WorkoutSummaryCard(
              workouts: workouts,
              recentLogs: workoutLogs,
              onOpenTimer: () =>
                  ref.read(selectedTabProvider.notifier).state = 3,
              onStartWorkout: (plan) {
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => WorkoutPlayerScreen(plan: plan),
                  ),
                );
              },
            ),
            const SizedBox(height: 22),

            // ---- This Week Insights Section ----
            Padding(
              padding: const EdgeInsets.only(left: 4, bottom: 10),
              child: Text(
                'This Week',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.2,
                ),
              ),
            ),
            _WeeklyDietCard(
              report: weeklyDiet,
              settings: settings,
              onTap: () => ref.read(selectedTabProvider.notifier).state = 1,
            ),
            const SizedBox(height: 14),
            _WeightPaceCard(
              report: weightPace,
              unit: settings.weightUnit,
              onTap: () => ref.read(selectedTabProvider.notifier).state = 4,
            ),
            const SizedBox(height: 14),
            _WeeklyConsistencyCard(
              report: weeklyConsistency,
              onOpenTimer: () =>
                  ref.read(selectedTabProvider.notifier).state = 3,
              onOpenFasting: () =>
                  ref.read(selectedTabProvider.notifier).state = 2,
            ),
            const SizedBox(height: 16),

            // ---- Backup Status Pill ----
            InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () {
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const SettingsScreen(),
                  ),
                );
              },
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: scheme.outlineVariant.withValues(alpha: 0.4),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      settings.lastBackupAt != null
                          ? Icons.cloud_done_outlined
                          : Icons.cloud_upload_outlined,
                      size: 20,
                      color: scheme.primary,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        settings.lastBackupAt != null
                            ? 'Last Google Drive backup: ${VitalFormatters.dateTimeShort(settings.lastBackupAt!)}'
                            : 'Offline-first local data • Tap to configure Google Drive backup',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                    Icon(
                      Icons.chevron_right_rounded,
                      size: 18,
                      color: scheme.onSurfaceVariant,
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 18),
            Center(
              child: Text(
                'Made by Big Boy',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: scheme.onSurfaceVariant.withValues(alpha: 0.75),
                  letterSpacing: 0.4,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NutritionSummaryCard extends StatelessWidget {
  final MacroTotals totals;
  final AppSettings settings;
  final VoidCallback onTap;

  const _NutritionSummaryCard({
    required this.totals,
    required this.settings,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final calGoal = settings.dailyCalories.clamp(1, 20000);
    final calProgress = (totals.calories / calGoal).clamp(0.0, 1.0);
    final remaining = (calGoal - totals.calories).round();

    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      Icon(Icons.local_fire_department_rounded,
                          color: VitalColors.calories, size: 20),
                      const SizedBox(width: 8),
                      Text(
                        'Calories & Macros',
                        style: theme.textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                    ],
                  ),
                  Text(
                    remaining >= 0
                        ? '$remaining kcal left'
                        : '${remaining.abs()} kcal over',
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: remaining >= 0 ? scheme.primary : scheme.error,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  SizedBox(
                    width: 90,
                    height: 90,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        SizedBox.expand(
                          child: CircularProgressIndicator(
                            value: calProgress,
                            strokeWidth: 7.5,
                            strokeCap: StrokeCap.round,
                            backgroundColor: scheme.surfaceContainerHighest,
                            valueColor: const AlwaysStoppedAnimation(
                              VitalColors.calories,
                            ),
                          ),
                        ),
                        Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              totals.calories.round().toString(),
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w800,
                                height: 1.1,
                              ),
                            ),
                            Text(
                              '/ $calGoal',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 18),
                  Expanded(
                    child: Column(
                      children: [
                        _MiniMacroBar(
                          label: 'Protein',
                          value: totals.protein,
                          goal: settings.dailyProtein,
                          color: VitalColors.protein,
                        ),
                        const SizedBox(height: 8),
                        _MiniMacroBar(
                          label: 'Carbs',
                          value: totals.carbs,
                          goal: settings.dailyCarbs,
                          color: VitalColors.carbs,
                        ),
                        const SizedBox(height: 8),
                        _MiniMacroBar(
                          label: 'Fat',
                          value: totals.fat,
                          goal: settings.dailyFat,
                          color: VitalColors.fat,
                        ),
                      ],
                    ),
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

class _MiniMacroBar extends StatelessWidget {
  final String label;
  final double value;
  final double goal;
  final Color color;

  const _MiniMacroBar({
    required this.label,
    required this.value,
    required this.goal,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final pct = goal > 0 ? (value / goal).clamp(0.0, 1.0) : 0.0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(label, style: theme.textTheme.labelMedium),
            Text(
              '${value.round()}g / ${goal.round()}g',
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: LinearProgressIndicator(
            value: pct,
            minHeight: 6,
            backgroundColor: theme.colorScheme.surfaceContainerHighest,
            valueColor: AlwaysStoppedAnimation(color),
          ),
        ),
      ],
    );
  }
}

class _FastingSummaryCard extends StatelessWidget {
  final FastSession? activeFast;
  final DateTime now;
  final double defaultFastHours;
  final VoidCallback onOpenFasting;
  final VoidCallback onQuickStart;
  final VoidCallback onQuickEnd;

  const _FastingSummaryCard({
    required this.activeFast,
    required this.now,
    required this.defaultFastHours,
    required this.onOpenFasting,
    required this.onQuickStart,
    required this.onQuickEnd,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final fast = activeFast;

    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onOpenFasting,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: VitalColors.fasting.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(
                  Icons.hourglass_bottom_rounded,
                  color: VitalColors.fasting,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: fast != null
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Fasting • ${VitalFormatters.hms(fast.elapsedAt(now))}',
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 4),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(6),
                            child: LinearProgressIndicator(
                              value: fast.progressAt(now),
                              minHeight: 6,
                              backgroundColor: scheme.surfaceContainerHighest,
                              valueColor: const AlwaysStoppedAnimation(
                                VitalColors.fasting,
                              ),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            fast.reachedGoalAt(now)
                                ? '${fast.targetHours.toStringAsFixed(0)}h goal reached!'
                                : 'Goal: ${fast.targetHours.toStringAsFixed(0)}h • Ends ${DateFormat('h:mm a').format(fast.targetEndTime)}',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Intermittent Fasting',
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Not fasting right now (${defaultFastHours.toStringAsFixed(0)}h default)',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
              ),
              const SizedBox(width: 8),
              if (fast != null)
                OutlinedButton(
                  onPressed: onQuickEnd,
                  child: const Text('End'),
                )
              else
                FilledButton.tonal(
                  onPressed: onQuickStart,
                  child: const Text('Start'),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _WeightSummaryCard extends StatelessWidget {
  final WeightLog? latest;
  final double? delta7dKg;
  final AppSettings settings;
  final VoidCallback onTap;
  final VoidCallback onQuickAdd;

  const _WeightSummaryCard({
    required this.latest,
    required this.delta7dKg,
    required this.settings,
    required this.onTap,
    required this.onQuickAdd,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: scheme.primaryContainer,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(
                  Icons.monitor_weight_rounded,
                  color: scheme.onPrimaryContainer,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      latest != null
                          ? VitalFormatters.weightValue(
                              latest!.weightKg,
                              settings.weightUnit,
                            )
                          : 'Weight Tracker',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      latest != null
                          ? [
                              'Last: ${VitalFormatters.friendlyDate(latest!.loggedAt)}',
                              if (delta7dKg != null)
                                '7d: ${VitalFormatters.weightDelta(delta7dKg!, settings.weightUnit)}',
                            ].join(' • ')
                          : 'Tap + to record your first weigh-in',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton.filledTonal(
                tooltip: 'Log Weight',
                onPressed: onQuickAdd,
                icon: const Icon(Icons.add_rounded),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _WorkoutSummaryCard extends StatelessWidget {
  final List<WorkoutPlan> workouts;
  final List<WorkoutLog> recentLogs;
  final VoidCallback onOpenTimer;
  final ValueChanged<WorkoutPlan> onStartWorkout;

  const _WorkoutSummaryCard({
    required this.workouts,
    required this.recentLogs,
    required this.onOpenTimer,
    required this.onStartWorkout,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final featured = workouts.isNotEmpty ? workouts.first : null;
    final lastCompleted = recentLogs.isNotEmpty ? recentLogs.first : null;

    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onOpenTimer,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: VitalColors.phaseWork.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: const Icon(
                      Icons.timer_rounded,
                      color: VitalColors.phaseWork,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          featured?.name ?? 'Interval Workouts',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          featured != null
                              ? '${featured.exercises.length} exercises • ${VitalFormatters.compactDuration(featured.totalDurationSeconds)}'
                              : 'Create a custom named-exercise workout',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (featured != null)
                    FilledButton.icon(
                      onPressed: () => onStartWorkout(featured),
                      icon: const Icon(Icons.play_arrow_rounded, size: 18),
                      label: const Text('Go'),
                    ),
                ],
              ),
              if (lastCompleted != null) ...[
                const SizedBox(height: 10),
                Text(
                  'Last completed: ${lastCompleted.workoutName} (${VitalFormatters.dateTimeShort(lastCompleted.completedAt)})',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _WeeklyDietCard extends StatelessWidget {
  final WeeklyDietReport report;
  final AppSettings settings;
  final VoidCallback onTap;

  const _WeeklyDietCard({
    required this.report,
    required this.settings,
    required this.onTap,
  });

  Color _statusColor(DietMetricStatus status, ColorScheme scheme) {
    return switch (status) {
      DietMetricStatus.onTrack => VitalColors.phaseWork,
      DietMetricStatus.high => VitalColors.carbs,
      DietMetricStatus.low => VitalColors.fat,
    };
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.insights_rounded,
                        color: scheme.primary,
                        size: 20,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'How Is My Diet This Week?',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 2),
              Text(
                report.hasData
                    ? 'Last 7 completed days • ${report.daysLogged}/7 days logged'
                    : 'Last 7 completed days (excludes incomplete Today)',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 12),
              if (!report.hasData)
                Text(
                  'Log food for a completed day to see your weekly macro scorecard.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                )
              else ...[
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: report.verdicts.map((v) {
                    final color = _statusColor(v.status, scheme);
                    return Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: color.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        v.label,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: color,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 14),
                _WeeklyAvgBar(
                  label: 'Calories',
                  avg: report.avgCalories,
                  goal: settings.dailyCalories.toDouble(),
                  unit: 'kcal',
                  color: VitalColors.calories,
                ),
                const SizedBox(height: 8),
                _WeeklyAvgBar(
                  label: 'Protein',
                  avg: report.avgProtein,
                  goal: settings.dailyProtein,
                  unit: 'g',
                  color: VitalColors.protein,
                ),
                const SizedBox(height: 8),
                _WeeklyAvgBar(
                  label: 'Carbs',
                  avg: report.avgCarbs,
                  goal: settings.dailyCarbs,
                  unit: 'g',
                  color: VitalColors.carbs,
                ),
                const SizedBox(height: 8),
                _WeeklyAvgBar(
                  label: 'Fat',
                  avg: report.avgFat,
                  goal: settings.dailyFat,
                  unit: 'g',
                  color: VitalColors.fat,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _WeeklyAvgBar extends StatelessWidget {
  final String label;
  final double avg;
  final double goal;
  final String unit;
  final Color color;

  const _WeeklyAvgBar({
    required this.label,
    required this.avg,
    required this.goal,
    required this.unit,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final pct = goal > 0 ? (avg / goal).clamp(0.0, 1.0) : 0.0;
    final suffix = unit == 'kcal' ? ' kcal/d' : 'g/d';
    final goalSuffix = unit == 'kcal' ? '' : 'g';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(label, style: theme.textTheme.labelMedium),
            Text(
              '${avg.round()}$suffix  /  ${goal.round()}$goalSuffix',
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: LinearProgressIndicator(
            value: pct,
            minHeight: 6,
            backgroundColor: theme.colorScheme.surfaceContainerHighest,
            valueColor: AlwaysStoppedAnimation(color),
          ),
        ),
      ],
    );
  }
}

class _WeightPaceCard extends StatelessWidget {
  final WeightPaceReport report;
  final WeightUnit unit;
  final VoidCallback onTap;

  const _WeightPaceCard({
    required this.report,
    required this.unit,
    required this.onTap,
  });

  double _toUnit(double kg) =>
      unit == WeightUnit.lbs ? kg * 2.2046226218 : kg;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final unitSuffix = '${unit.name}/wk';
    final targetDisplay = _toUnit(report.targetLossKgPerWeek).toStringAsFixed(1);

    final (String badgeText, Color badgeColor) = switch (report.status) {
      WeightPaceStatus.baseline => ('Baseline', scheme.primary),
      WeightPaceStatus.onPace => ('On pace', VitalColors.phaseWork),
      WeightPaceStatus.slower => ('Behind target', VitalColors.carbs),
      WeightPaceStatus.maintaining => ('Maintaining', scheme.secondary),
      WeightPaceStatus.gaining => ('Gaining', VitalColors.fat),
    };

    String headline;
    if (report.isBaselinePending) {
      headline = 'Target: -$targetDisplay $unitSuffix';
    } else {
      final actualLoss = _toUnit(report.actualLossKgPerWeek!);
      final sign = actualLoss >= 0 ? '-' : '+';
      headline = '$sign${actualLoss.abs().toStringAsFixed(2)} $unitSuffix';
    }

    final detailParts = <String>[];
    if (report.isBaselinePending) {
      if (report.weighInCount == 0) {
        detailParts.add('Log your first weigh-in to start tracking');
      } else {
        final dayNum = report.spanDays.floor() + 1;
        detailParts.add('Building 7-day trend (Day $dayNum)');
        if (report.totalChangeKg != null) {
          detailParts.add(
            '${VitalFormatters.weightDelta(report.totalChangeKg!, unit)} so far',
          );
        }
      }
    } else {
      detailParts.add('Target: -$targetDisplay $unitSuffix');
      if (report.totalChangeKg != null) {
        detailParts.add(
          'Net: ${VitalFormatters.weightDelta(report.totalChangeKg!, unit)} over ${report.spanDays.round()}d',
        );
      }
    }
    if (report.effectiveStartDate != null && report.weighInCount > 0) {
      detailParts.add(
        'Since ${DateFormat('MMM d').format(report.effectiveStartDate!)}',
      );
    }

    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.trending_down_rounded,
                        color: badgeColor,
                        size: 20,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'Weight Loss Pace',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: badgeColor.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      badgeText,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: badgeColor,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                headline,
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                detailParts.join(' • '),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _WeeklyConsistencyCard extends StatelessWidget {
  final WeeklyConsistencyReport report;
  final VoidCallback onOpenTimer;
  final VoidCallback onOpenFasting;

  const _WeeklyConsistencyCard({
    required this.report,
    required this.onOpenTimer,
    required this.onOpenFasting,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.bolt_rounded,
                  color: VitalColors.phaseWork,
                  size: 20,
                ),
                const SizedBox(width: 8),
                Text(
                  'Workouts & Fasting (7d)',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: onOpenTimer,
                    child: Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: scheme.surfaceContainerLow,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Workouts',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '${report.workoutsCompleted}',
                            style: theme.textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          Text(
                            report.totalWorkoutSeconds > 0
                                ? '${VitalFormatters.compactDuration(report.totalWorkoutSeconds)} active'
                                : 'No sessions yet',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: onOpenFasting,
                    child: Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: scheme.surfaceContainerLow,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Fasts Completed',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '${report.completedFasts}',
                            style: theme.textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          Text(
                            report.completedFasts > 0
                                ? 'avg ${VitalFormatters.compactDuration(report.averageFastDuration.inSeconds)}'
                                : 'No fasts yet',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
