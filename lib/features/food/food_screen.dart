import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../data/models/models.dart';
import '../../providers/app_providers.dart';
import 'add_food_sheet.dart';

class FoodScreen extends ConsumerWidget {
  const FoodScreen({super.key});

  Future<void> _openAddFood(
    BuildContext context,
    WidgetRef ref,
    MealType mealType, {
    int initialTab = 0,
  }) async {
    final date = ref.read(selectedFoodDateProvider);
    await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => AddFoodScreen(
          date: date,
          initialMealType: mealType,
          initialTab: initialTab,
        ),
      ),
    );
  }

  Future<void> _editFoodLogSheet(
    BuildContext context,
    WidgetRef ref,
    FoodLog log,
  ) async {
    final servingsCtrl =
        TextEditingController(text: log.servings.toStringAsFixed(1));
    final unitCalories = log.servings > 0 ? log.calories / log.servings : log.calories;
    final unitProtein = log.servings > 0 ? log.protein / log.servings : log.protein;
    final unitCarbs = log.servings > 0 ? log.carbs / log.servings : log.carbs;
    final unitFat = log.servings > 0 ? log.fat / log.servings : log.fat;
    MealType selectedMeal = log.mealType;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          final mult = double.tryParse(servingsCtrl.text.trim()) ?? log.servings;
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
                  log.foodName,
                  style: Theme.of(ctx)
                      .textTheme
                      .titleLarge
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
                Text(
                  log.servingUnit,
                  style: Theme.of(ctx).textTheme.bodySmall?.copyWith(
                        color: Theme.of(ctx).colorScheme.onSurfaceVariant,
                      ),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: servingsCtrl,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'Servings'),
                  onChanged: (_) => setModalState(() {}),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<MealType>(
                  initialValue: selectedMeal,
                  decoration: const InputDecoration(labelText: 'Meal'),
                  items: MealType.values
                      .map(
                        (m) => DropdownMenuItem(value: m, child: Text(m.label)),
                      )
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setModalState(() => selectedMeal = v);
                  },
                ),
                const SizedBox(height: 12),
                Text(
                  '${(unitCalories * mult).round()} kcal • '
                  'P ${(unitProtein * mult).toStringAsFixed(1)}g • '
                  'C ${(unitCarbs * mult).toStringAsFixed(1)}g • '
                  'F ${(unitFat * mult).toStringAsFixed(1)}g',
                  style: Theme.of(ctx).textTheme.labelLarge?.copyWith(
                        color: Theme.of(ctx).colorScheme.primary,
                      ),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: () async {
                      final safeMult = mult <= 0 ? 1.0 : mult;
                      await ref.read(foodLogsProvider.notifier).updateLog(
                            log.copyWith(
                              mealType: selectedMeal,
                              servings: safeMult,
                              calories: unitCalories * safeMult,
                              protein: unitProtein * safeMult,
                              carbs: unitCarbs * safeMult,
                              fat: unitFat * safeMult,
                            ),
                          );
                      if (ctx.mounted) Navigator.pop(ctx);
                    },
                    child: const Text('Update Entry'),
                  ),
                ),
                if (log.id != null) ...[
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Theme.of(ctx).colorScheme.error,
                        side: BorderSide(
                          color: Theme.of(ctx)
                              .colorScheme
                              .error
                              .withValues(alpha: 0.5),
                        ),
                      ),
                      onPressed: () async {
                        await ref
                            .read(foodLogsProvider.notifier)
                            .deleteLog(log.id!);
                        if (ctx.mounted) Navigator.pop(ctx);
                      },
                      icon: const Icon(Icons.delete_outline_rounded, size: 18),
                      label: const Text('Delete Entry'),
                    ),
                  ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final date = ref.watch(selectedFoodDateProvider);
    final settings = ref.watch(settingsProvider).valueOrNull ?? const AppSettings();
    final logs = ref.watch(foodLogsProvider).valueOrNull ?? const <FoodLog>[];
    final totals = MacroTotals.fromLogs(logs);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Food & Macros'),
        actions: [
          IconButton(
            tooltip: 'AI Meal Estimator',
            icon: const Icon(Icons.auto_awesome_rounded),
            onPressed: () =>
                _openAddFood(context, ref, _defaultMealForNow(), initialTab: 1),
          ),
          IconButton(
            tooltip: 'Scan Barcode',
            icon: const Icon(Icons.qr_code_scanner_rounded),
            onPressed: () =>
                _openAddFood(context, ref, _defaultMealForNow(), initialTab: 2),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openAddFood(context, ref, _defaultMealForNow()),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Log Food'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
        children: [
          // ---- Date Switcher ----
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              IconButton(
                onPressed: () {
                  ref.read(selectedFoodDateProvider.notifier).state =
                      date.subtract(const Duration(days: 1));
                },
                icon: const Icon(Icons.chevron_left_rounded),
              ),
              TextButton.icon(
                onPressed: () async {
                  final picked = await showDatePicker(
                    context: context,
                    initialDate: date,
                    firstDate: DateTime(2020),
                    lastDate: DateTime.now().add(const Duration(days: 30)),
                  );
                  if (picked != null) {
                    ref.read(selectedFoodDateProvider.notifier).state = picked;
                  }
                },
                icon: const Icon(Icons.calendar_today_rounded, size: 16),
                label: Text(
                  VitalFormatters.friendlyDate(date),
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              IconButton(
                onPressed: () {
                  ref.read(selectedFoodDateProvider.notifier).state =
                      date.add(const Duration(days: 1));
                },
                icon: const Icon(Icons.chevron_right_rounded),
              ),
            ],
          ),
          const SizedBox(height: 8),

          // ---- Macro Summary Card ----
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${totals.calories.round()} kcal',
                            style: theme.textTheme.headlineSmall?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          Text(
                            'Goal: ${settings.dailyCalories} kcal',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: (settings.dailyCalories - totals.calories >= 0
                                  ? scheme.primaryContainer
                                  : scheme.errorContainer)
                              .withValues(alpha: 0.7),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          settings.dailyCalories - totals.calories >= 0
                              ? '${(settings.dailyCalories - totals.calories).round()} left'
                              : '${(totals.calories - settings.dailyCalories).round()} over',
                          style: theme.textTheme.labelLarge?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: LinearProgressIndicator(
                      value: settings.dailyCalories > 0
                          ? (totals.calories / settings.dailyCalories)
                              .clamp(0.0, 1.0)
                          : 0,
                      minHeight: 8,
                      backgroundColor: scheme.surfaceContainerHighest,
                      valueColor: const AlwaysStoppedAnimation(
                        VitalColors.calories,
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: _MacroColumn(
                          label: 'Protein',
                          value: totals.protein,
                          goal: settings.dailyProtein,
                          color: VitalColors.protein,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _MacroColumn(
                          label: 'Carbs',
                          value: totals.carbs,
                          goal: settings.dailyCarbs,
                          color: VitalColors.carbs,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _MacroColumn(
                          label: 'Fat',
                          value: totals.fat,
                          goal: settings.dailyFat,
                          color: VitalColors.fat,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),

          // ---- Meal Sections ----
          ...MealType.values.map((meal) {
            final mealLogs = logs.where((l) => l.mealType == meal).toList();
            final mealTotals = MacroTotals.fromLogs(mealLogs);
            return Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Card(
                child: Column(
                  children: [
                    ListTile(
                      title: Text(
                        meal.label,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      subtitle: Text(
                        mealLogs.isEmpty
                            ? 'No items logged'
                            : '${mealTotals.calories.round()} kcal • '
                                'P ${mealTotals.protein.round()}g • '
                                'C ${mealTotals.carbs.round()}g • '
                                'F ${mealTotals.fat.round()}g',
                      ),
                      trailing: IconButton.filledTonal(
                        tooltip: 'Add to ${meal.label}',
                        onPressed: () => _openAddFood(context, ref, meal),
                        icon: const Icon(Icons.add_rounded, size: 20),
                      ),
                    ),
                    if (mealLogs.isNotEmpty) const Divider(height: 1),
                    ...mealLogs.map((log) {
                      return ListTile(
                        dense: true,
                        onTap: () => _editFoodLogSheet(context, ref, log),
                        title: Text(
                          log.foodName,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        subtitle: Text(
                          '${log.servings == 1 ? log.servingUnit : '${log.servings.toStringAsFixed(1)} × ${log.servingUnit}'} • '
                          'P ${log.protein.round()}g  C ${log.carbs.round()}g  F ${log.fat.round()}g',
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              '${log.calories.round()}',
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(width: 4),
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              icon: const Icon(
                                Icons.delete_outline_rounded,
                                size: 18,
                              ),
                              onPressed: () {
                                if (log.id != null) {
                                  ref
                                      .read(foodLogsProvider.notifier)
                                      .deleteLog(log.id!);
                                }
                              },
                            ),
                          ],
                        ),
                      );
                    }),
                  ],
                ),
              ),
            );
          }),
        ],
      ),
    );
  }

  MealType _defaultMealForNow() {
    final h = DateTime.now().hour;
    if (h < 11) return MealType.breakfast;
    if (h < 15) return MealType.lunch;
    if (h < 21) return MealType.dinner;
    return MealType.snack;
  }
}

class _MacroColumn extends StatelessWidget {
  final String label;
  final double value;
  final double goal;
  final Color color;

  const _MacroColumn({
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
        Text(
          label,
          style: theme.textTheme.labelSmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          '${value.round()}g / ${goal.round()}g',
          style: theme.textTheme.labelMedium?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 5),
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
