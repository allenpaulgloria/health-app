import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/utils/formatters.dart';
import '../../data/models/models.dart';
import '../../providers/app_providers.dart';

class WorkoutEditorScreen extends ConsumerStatefulWidget {
  final WorkoutPlan? existing;

  const WorkoutEditorScreen({super.key, this.existing});

  @override
  ConsumerState<WorkoutEditorScreen> createState() =>
      _WorkoutEditorScreenState();
}

class _WorkoutEditorScreenState extends ConsumerState<WorkoutEditorScreen> {
  late final TextEditingController _nameCtrl;
  int _prepSeconds = 10;
  int _cooldownSeconds = 60;
  int _rounds = 1;
  int _restBetweenRoundsSeconds = 45;
  late List<WorkoutExercise> _exercises;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _nameCtrl = TextEditingController(text: e?.name ?? '');
    _prepSeconds = e?.prepSeconds ?? 10;
    _cooldownSeconds = e?.cooldownSeconds ?? 60;
    _rounds = e?.rounds ?? 1;
    _restBetweenRoundsSeconds = e?.restBetweenRoundsSeconds ?? 45;
    _exercises = e != null
        ? List<WorkoutExercise>.from(e.exercises)
        : [
            const WorkoutExercise(
              sortOrder: 0,
              name: 'Jumping Jacks',
              workSeconds: 40,
              restSeconds: 15,
            ),
          ];
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    super.dispose();
  }

  WorkoutPlan _buildDraftPlan() {
    return WorkoutPlan(
      id: widget.existing?.id,
      name: _nameCtrl.text.trim().isEmpty ? 'My Workout' : _nameCtrl.text.trim(),
      prepSeconds: _prepSeconds,
      cooldownSeconds: _cooldownSeconds,
      rounds: _rounds,
      restBetweenRoundsSeconds: _restBetweenRoundsSeconds,
      updatedAt: DateTime.now(),
      exercises: [
        for (int i = 0; i < _exercises.length; i++)
          _exercises[i].copyWith(sortOrder: i),
      ],
    );
  }

  Future<void> _showExerciseSheet({int? editIndex}) async {
    final existing = editIndex != null ? _exercises[editIndex] : null;
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    int workSec = existing?.workSeconds ?? 40;
    int restSec = existing?.restSeconds ?? 15;

    final saved = await showModalBottomSheet<WorkoutExercise>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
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
                  existing == null ? 'Add Named Exercise' : 'Edit Exercise',
                  style: Theme.of(ctx)
                      .textTheme
                      .titleLarge
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: nameCtrl,
                  autofocus: true,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(
                    labelText: 'Exercise Name',
                    hintText: 'e.g. Push-Ups, Burpees, Plank',
                  ),
                ),
                const SizedBox(height: 16),
                _SecondsPickerRow(
                  label: 'Work Duration',
                  seconds: workSec,
                  presets: const [20, 30, 40, 45, 60, 90],
                  minSeconds: 5,
                  onChanged: (v) => setModalState(() => workSec = v),
                ),
                const SizedBox(height: 14),
                _SecondsPickerRow(
                  label: 'Rest After Exercise',
                  seconds: restSec,
                  presets: const [0, 10, 15, 20, 30, 45],
                  minSeconds: 0,
                  onChanged: (v) => setModalState(() => restSec = v),
                ),
                const SizedBox(height: 18),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: () {
                      final name = nameCtrl.text.trim();
                      if (name.isEmpty) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Please enter an exercise name.'),
                          ),
                        );
                        return;
                      }
                      Navigator.pop(
                        ctx,
                        WorkoutExercise(
                          sortOrder: editIndex ?? _exercises.length,
                          name: name,
                          workSeconds: workSec,
                          restSeconds: restSec,
                        ),
                      );
                    },
                    child: Text(existing == null ? 'Add Exercise' : 'Update'),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );

    if (saved == null) return;
    setState(() {
      if (editIndex != null) {
        _exercises[editIndex] = saved;
      } else {
        _exercises.add(saved);
      }
    });
  }

  Future<void> _saveWorkout() async {
    if (_exercises.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Add at least one exercise first.')),
      );
      return;
    }
    final plan = _buildDraftPlan();
    await ref.read(workoutsProvider.notifier).savePlan(plan);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final totalSec = _buildDraftPlan().totalDurationSeconds;

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.existing == null ? 'New Workout' : 'Edit Workout'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: FilledButton(
              onPressed: _saveWorkout,
              child: const Text('Save'),
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
        children: [
          // ---- Total Duration Banner ----
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: scheme.primaryContainer.withValues(alpha: 0.45),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Total Workout Time',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
                Text(
                  VitalFormatters.compactDuration(totalSec),
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: scheme.primary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // ---- Workout Setup Card ----
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    controller: _nameCtrl,
                    textCapitalization: TextCapitalization.words,
                    decoration: const InputDecoration(
                      labelText: 'Workout Name',
                      hintText: 'e.g. Morning HIIT Circuit',
                    ),
                  ),
                  const SizedBox(height: 16),
                  _SecondsPickerRow(
                    label: 'Prep Time (before exercise 1)',
                    seconds: _prepSeconds,
                    presets: const [0, 5, 10, 15, 30],
                    minSeconds: 0,
                    onChanged: (v) => setState(() => _prepSeconds = v),
                  ),
                  const SizedBox(height: 14),
                  _SecondsPickerRow(
                    label: 'Cooldown Time (at end)',
                    seconds: _cooldownSeconds,
                    presets: const [0, 30, 45, 60, 90, 120],
                    minSeconds: 0,
                    onChanged: (v) => setState(() => _cooldownSeconds = v),
                  ),
                  const Divider(height: 24),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Rounds / Circuits',
                        style: theme.textTheme.labelLarge,
                      ),
                      Row(
                        children: [
                          IconButton.outlined(
                            onPressed: _rounds > 1
                                ? () => setState(() => _rounds--)
                                : null,
                            icon: const Icon(Icons.remove_rounded, size: 18),
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            child: Text(
                              '$_rounds',
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          IconButton.outlined(
                            onPressed: _rounds < 10
                                ? () => setState(() => _rounds++)
                                : null,
                            icon: const Icon(Icons.add_rounded, size: 18),
                          ),
                        ],
                      ),
                    ],
                  ),
                  if (_rounds > 1) ...[
                    const SizedBox(height: 12),
                    _SecondsPickerRow(
                      label: 'Rest Between Rounds',
                      seconds: _restBetweenRoundsSeconds,
                      presets: const [0, 30, 45, 60, 90],
                      minSeconds: 0,
                      onChanged: (v) =>
                          setState(() => _restBetweenRoundsSeconds = v),
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 18),

          // ---- Ordered Named Exercises ----
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Ordered Exercises (${_exercises.length})',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    'Drag the handle to reorder sequence',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
              FilledButton.tonalIcon(
                onPressed: () => _showExerciseSheet(),
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('Add'),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Card(
            child: _exercises.isEmpty
                ? const Padding(
                    padding: EdgeInsets.all(24),
                    child: Center(
                      child: Text('Tap "Add" to add your first named exercise.'),
                    ),
                  )
                : ReorderableListView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: _exercises.length,
                    onReorderItem: (oldIndex, newIndex) {
                      setState(() {
                        final item = _exercises.removeAt(oldIndex);
                        _exercises.insert(newIndex, item);
                      });
                    },
                    itemBuilder: (context, idx) {
                      final ex = _exercises[idx];
                      return ListTile(
                        key: ValueKey('ex_${idx}_${ex.name}_${ex.workSeconds}'),
                        leading: ReorderableDragStartListener(
                          index: idx,
                          child: Container(
                            width: 34,
                            height: 34,
                            decoration: BoxDecoration(
                              color: scheme.surfaceContainerHigh,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: const Icon(
                              Icons.drag_handle_rounded,
                              size: 20,
                            ),
                          ),
                        ),
                        title: Text(
                          '${idx + 1}. ${ex.name}',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        subtitle: Text(
                          'Work ${VitalFormatters.compactDuration(ex.workSeconds)}'
                          '${ex.restSeconds > 0 ? ' • Rest ${VitalFormatters.compactDuration(ex.restSeconds)}' : ' • No rest'}',
                        ),
                        onTap: () => _showExerciseSheet(editIndex: idx),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              tooltip: 'Duplicate',
                              icon: const Icon(Icons.copy_rounded, size: 18),
                              onPressed: () {
                                setState(() {
                                  _exercises.insert(idx + 1, ex);
                                });
                              },
                            ),
                            IconButton(
                              tooltip: 'Delete',
                              icon: const Icon(
                                Icons.delete_outline_rounded,
                                size: 20,
                              ),
                              onPressed: () {
                                setState(() {
                                  _exercises.removeAt(idx);
                                });
                              },
                            ),
                          ],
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

class _SecondsPickerRow extends StatelessWidget {
  final String label;
  final int seconds;
  final List<int> presets;
  final int minSeconds;
  final ValueChanged<int> onChanged;

  const _SecondsPickerRow({
    required this.label,
    required this.seconds,
    required this.presets,
    required this.minSeconds,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(label, style: theme.textTheme.labelLarge),
            Row(
              children: [
                IconButton(
                  visualDensity: VisualDensity.compact,
                  onPressed: seconds - 5 >= minSeconds
                      ? () => onChanged(seconds - 5)
                      : null,
                  icon: const Icon(Icons.remove_circle_outline_rounded, size: 20),
                ),
                Text(
                  VitalFormatters.compactDuration(seconds),
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  onPressed: () => onChanged((seconds + 5).clamp(minSeconds, 3600)),
                  icon: const Icon(Icons.add_circle_outline_rounded, size: 20),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 4),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: presets
              .map(
                (p) => ChoiceChip(
                  label: Text(p == 0 ? 'Off' : VitalFormatters.compactDuration(p)),
                  selected: seconds == p,
                  visualDensity: VisualDensity.compact,
                  onSelected: (_) => onChanged(p),
                ),
              )
              .toList(),
        ),
      ],
    );
  }
}
