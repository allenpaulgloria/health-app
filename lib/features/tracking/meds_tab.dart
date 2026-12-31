import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../data/models/models.dart';
import '../../providers/app_providers.dart';
import '../../services/weigh_in_reminder_service.dart';

Future<bool> _confirmDeleteMedItem(BuildContext context, MedItem item) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text('Delete ${item.name}?'),
      content: const Text(
        'This removes the item and cancels its reminder. Your past logged intake dates will remain in history.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: Theme.of(ctx).colorScheme.error,
            foregroundColor: Theme.of(ctx).colorScheme.onError,
          ),
          onPressed: () => Navigator.pop(ctx, true),
          child: const Text('Delete'),
        ),
      ],
    ),
  );
  return confirmed == true;
}

/// Modal sheet to create or edit a customizable Medication or Supplement
/// (including its optional per-item Daily/Weekly notification schedule).
Future<void> showMedItemEditorSheet(
  BuildContext context,
  WidgetRef ref, {
  MedItem? existing,
}) async {
  final nameCtrl = TextEditingController(text: existing?.name ?? '');
  final dosageCtrl = TextEditingController(text: existing?.dosage ?? '');
  final noteCtrl = TextEditingController(text: existing?.note ?? '');

  MedCategory category = existing?.category ?? MedCategory.supplement;
  MedCadence cadence = existing?.cadence ?? MedCadence.daily;
  bool reminderEnabled = existing?.reminderEnabled ?? false;
  int reminderWeekday = existing?.reminderWeekday ?? DateTime.sunday;
  int reminderHour = existing?.reminderHour ?? 8;
  int reminderMinute = existing?.reminderMinute ?? 0;

  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => Consumer(
      builder: (ctx, modalRef, _) => StatefulBuilder(
        builder: (ctx, setModalState) {
        final theme = Theme.of(ctx);
        return Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            4,
            20,
            MediaQuery.of(ctx).viewInsets.bottom + 24,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  existing == null
                      ? 'Add Medication / Supplement'
                      : 'Edit ${existing.name}',
                  style: theme.textTheme.titleLarge
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: nameCtrl,
                  autofocus: existing == null,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(
                    labelText: 'Name *',
                    hintText: 'e.g. Creatine, Vitamin D3, Multivitamin',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: dosageCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Dosage (optional)',
                    hintText: 'e.g. 5g, 2000 IU, 1 tablet',
                  ),
                ),
                const SizedBox(height: 14),
                Text('Category', style: theme.textTheme.labelLarge),
                const SizedBox(height: 6),
                SegmentedButton<MedCategory>(
                  segments: const [
                    ButtonSegment(
                      value: MedCategory.medication,
                      label: Text('Medication'),
                      icon: Icon(Icons.medication_outlined, size: 18),
                    ),
                    ButtonSegment(
                      value: MedCategory.supplement,
                      label: Text('Supplement'),
                      icon: Icon(Icons.science_outlined, size: 18),
                    ),
                  ],
                  selected: {category},
                  onSelectionChanged: (sel) =>
                      setModalState(() => category = sel.first),
                ),
                const SizedBox(height: 14),
                Text('Schedule Cadence', style: theme.textTheme.labelLarge),
                const SizedBox(height: 6),
                SegmentedButton<MedCadence>(
                  segments: const [
                    ButtonSegment(value: MedCadence.daily, label: Text('Daily')),
                    ButtonSegment(
                        value: MedCadence.weekly, label: Text('Weekly')),
                    ButtonSegment(
                        value: MedCadence.asNeeded, label: Text('As Needed')),
                  ],
                  selected: {cadence},
                  onSelectionChanged: (sel) =>
                      setModalState(() => cadence = sel.first),
                ),
                const SizedBox(height: 10),
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Push Reminder Notification'),
                  subtitle: Text(
                    cadence == MedCadence.weekly
                        ? 'Sends a weekly notification on chosen day & time'
                        : 'Sends a daily notification at chosen time',
                  ),
                  value: reminderEnabled,
                  onChanged: (v) async {
                    if (v) {
                      try {
                        final permitted = await modalRef
                            .read(weighInReminderServiceProvider)
                            .requestPermissionIfNeeded();
                        if (!ctx.mounted) return;
                        if (!permitted) {
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text(
                                  'Enable notifications in Android Settings to use reminders.',
                                ),
                              ),
                            );
                          }
                          return;
                        }
                      } catch (_) {
                        // Allow toggling cleanly on non-Android/test platforms
                      }
                    }
                    if (ctx.mounted) {
                      setModalState(() => reminderEnabled = v);
                    }
                  },
                ),
                if (reminderEnabled) ...[
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      if (cadence == MedCadence.weekly) ...[
                        Expanded(
                          child: DropdownButtonFormField<int>(
                            initialValue: reminderWeekday,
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
                                setModalState(() => reminderWeekday = val);
                              }
                            },
                          ),
                        ),
                        const SizedBox(width: 10),
                      ],
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () async {
                            final picked = await showTimePicker(
                              context: ctx,
                              initialTime: TimeOfDay(
                                hour: reminderHour,
                                minute: reminderMinute,
                              ),
                            );
                            if (picked != null) {
                              setModalState(() {
                                reminderHour = picked.hour;
                                reminderMinute = picked.minute;
                              });
                            }
                          },
                          icon: const Icon(Icons.access_time_rounded, size: 18),
                          label: Text(
                            TimeOfDay(
                              hour: reminderHour,
                              minute: reminderMinute,
                            ).format(ctx),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 12),
                TextField(
                  controller: noteCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Notes (optional)',
                    hintText: 'e.g. Take with food',
                  ),
                ),
                const SizedBox(height: 18),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: () async {
                      final name = nameCtrl.text.trim();
                      if (name.isEmpty) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Please enter a name.')),
                        );
                        return;
                      }
                      await modalRef.read(medItemsProvider.notifier).saveItem(
                            MedItem(
                              id: existing?.id,
                              name: name,
                              dosage: dosageCtrl.text.trim(),
                              category: category,
                              cadence: cadence,
                              reminderEnabled: reminderEnabled,
                              reminderWeekday: reminderWeekday,
                              reminderHour: reminderHour,
                              reminderMinute: reminderMinute,
                              note: noteCtrl.text.trim(),
                              createdAt: existing?.createdAt ?? DateTime.now(),
                            ),
                          );
                      if (ctx.mounted) Navigator.pop(ctx);
                    },
                    child: Text(existing == null ? 'Save Item' : 'Update Item'),
                  ),
                ),
                if (existing != null && existing.id != null) ...[
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: theme.colorScheme.error,
                        side: BorderSide(
                          color: theme.colorScheme.error.withValues(alpha: 0.5),
                        ),
                      ),
                      onPressed: () async {
                        final ok = await _confirmDeleteMedItem(ctx, existing);
                        if (!ok) return;
                        await modalRef
                            .read(medItemsProvider.notifier)
                            .deleteItem(existing.id!);
                        if (ctx.mounted) Navigator.pop(ctx);
                      },
                      icon: const Icon(Icons.delete_outline_rounded, size: 18),
                      label: const Text('Delete Item'),
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
      },
      ),
    ),
  );
}

Future<void> _showLogMedDateSheet(
  BuildContext context,
  WidgetRef ref,
  MedItem item, {
  MedLog? existingLog,
}) async {
  DateTime takenAt = existingLog?.takenAt ?? DateTime.now();
  final noteCtrl = TextEditingController(text: existingLog?.note ?? '');

  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => Consumer(
      builder: (ctx, modalRef, _) => StatefulBuilder(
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
                existingLog == null
                    ? 'Log ${item.name}'
                    : 'Edit ${item.name} Log',
                style: Theme.of(ctx)
                    .textTheme
                    .titleLarge
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
              if (item.dosage.isNotEmpty)
                Text(
                  item.dosage,
                  style: Theme.of(ctx).textTheme.bodySmall?.copyWith(
                        color: Theme.of(ctx).colorScheme.onSurfaceVariant,
                      ),
                ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () async {
                        final d = await showDatePicker(
                          context: ctx,
                          initialDate: takenAt,
                          firstDate: DateTime(2020),
                          lastDate: DateTime.now().add(const Duration(days: 1)),
                        );
                        if (d != null) {
                          setModalState(() {
                            takenAt = DateTime(
                              d.year,
                              d.month,
                              d.day,
                              takenAt.hour,
                              takenAt.minute,
                            );
                          });
                        }
                      },
                      icon: const Icon(Icons.calendar_today_rounded, size: 16),
                      label: Text(DateFormat('MMM d, y').format(takenAt)),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () async {
                        final t = await showTimePicker(
                          context: ctx,
                          initialTime: TimeOfDay.fromDateTime(takenAt),
                        );
                        if (t != null) {
                          setModalState(() {
                            takenAt = DateTime(
                              takenAt.year,
                              takenAt.month,
                              takenAt.day,
                              t.hour,
                              t.minute,
                            );
                          });
                        }
                      },
                      icon: const Icon(Icons.access_time_rounded, size: 16),
                      label: Text(DateFormat('h:mm a').format(takenAt)),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: noteCtrl,
                decoration: const InputDecoration(
                  labelText: 'Note (optional)',
                  hintText: 'e.g. With breakfast',
                ),
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () async {
                    await modalRef.read(medLogsProvider.notifier).saveLog(
                          MedLog(
                            id: existingLog?.id,
                            medItemId: item.id,
                            medName: item.name,
                            dosage: item.dosage,
                            takenAt: takenAt,
                            note: noteCtrl.text.trim(),
                          ),
                        );
                    if (ctx.mounted) Navigator.pop(ctx);
                  },
                  child: Text(existingLog == null ? 'Save Intake' : 'Update'),
                ),
              ),
            ],
          ),
        );
      },
      ),
    ),
  );
}

enum _MedFilter {
  all('All'),
  medication('Medications'),
  supplement('Supplements');

  const _MedFilter(this.label);
  final String label;
}

class MedsTab extends ConsumerStatefulWidget {
  const MedsTab({super.key});

  @override
  ConsumerState<MedsTab> createState() => _MedsTabState();
}

class _MedsTabState extends ConsumerState<MedsTab> {
  _MedFilter _filter = _MedFilter.all;

  Future<void> _showItemHistorySheet(MedItem item) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => Consumer(
        builder: (ctx, sheetRef, _) {
          final allLogs =
              sheetRef.watch(medLogsProvider).valueOrNull ?? const <MedLog>[];
          final itemLogs = allLogs
              .where(
                (l) =>
                    l.medItemId == item.id ||
                    (l.medItemId == null && l.medName == item.name),
              )
              .toList();
          final theme = Theme.of(ctx);
          final scheme = theme.colorScheme;

          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              item.name,
                              style: theme.textTheme.titleLarge
                                  ?.copyWith(fontWeight: FontWeight.w700),
                            ),
                            Text(
                              [
                                item.category.label,
                                if (item.dosage.isNotEmpty) item.dosage,
                                item.cadence.label,
                              ].join(' • '),
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'Edit Item',
                        icon: const Icon(Icons.edit_outlined),
                        onPressed: () {
                          Navigator.pop(ctx);
                          showMedItemEditorSheet(context, ref, existing: item);
                        },
                      ),
                      IconButton(
                        tooltip: 'Delete Item',
                        icon: Icon(Icons.delete_outline_rounded,
                            color: scheme.error),
                        onPressed: () async {
                          if (item.id == null) return;
                          final ok = await _confirmDeleteMedItem(ctx, item);
                          if (!ok) return;
                          await sheetRef
                              .read(medItemsProvider.notifier)
                              .deleteItem(item.id!);
                          if (ctx.mounted) Navigator.pop(ctx);
                        },
                      ),
                    ],
                  ),
                  if (item.note.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(
                      item.note,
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
                          onPressed: () async {
                            await ref.read(medLogsProvider.notifier).saveLog(
                                  MedLog(
                                    medItemId: item.id,
                                    medName: item.name,
                                    dosage: item.dosage,
                                    takenAt: DateTime.now(),
                                  ),
                                );
                          },
                          icon: const Icon(Icons.check_rounded, size: 18),
                          label: const Text('Log Now'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () =>
                              _showLogMedDateSheet(context, ref, item),
                          icon: const Icon(Icons.calendar_today_rounded,
                              size: 16),
                          label: const Text('Pick Date'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Text(
                    'Date History (${itemLogs.length})',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 6),
                  if (itemLogs.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      child: Center(
                        child: Text(
                          'No dates logged yet for ${item.name}.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    )
                  else
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxHeight: 280),
                      child: ListView.separated(
                        shrinkWrap: true,
                        itemCount: itemLogs.length,
                        separatorBuilder: (_, _) => const Divider(height: 1),
                        itemBuilder: (_, idx) {
                          final log = itemLogs[idx];
                          return ListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            leading: const Icon(
                              Icons.check_circle_outline_rounded,
                              color: VitalColors.phaseWork,
                              size: 20,
                            ),
                            title: Text(
                              DateFormat('EEE, MMM d, y • h:mm a')
                                  .format(log.takenAt),
                              style:
                                  const TextStyle(fontWeight: FontWeight.w600),
                            ),
                            subtitle:
                                log.note.isNotEmpty ? Text(log.note) : null,
                            onTap: () => _showLogMedDateSheet(
                              context,
                              ref,
                              item,
                              existingLog: log,
                            ),
                            trailing: IconButton(
                              icon: const Icon(Icons.delete_outline_rounded,
                                  size: 18),
                              onPressed: () {
                                if (log.id != null) {
                                  ref
                                      .read(medLogsProvider.notifier)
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
            ),
          );
        },
      ),
    );
  }

  String _reminderSummary(BuildContext context, MedItem item) {
    final timeStr = TimeOfDay(
      hour: item.reminderHour,
      minute: item.reminderMinute,
    ).format(context);
    if (item.cadence == MedCadence.weekly) {
      final day =
          (WeighInReminderService.weekdayLabels[item.reminderWeekday] ?? 'Sun')
              .substring(0, 3);
      return '$day $timeStr';
    }
    return 'Daily $timeStr';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final items = ref.watch(medItemsProvider).valueOrNull ?? const <MedItem>[];
    final logs = ref.watch(medLogsProvider).valueOrNull ?? const <MedLog>[];
    final todayKey = VitalFormatters.dateKey(DateTime.now());

    final filteredItems = items.where((i) {
      if (_filter == _MedFilter.medication) {
        return i.category == MedCategory.medication;
      }
      if (_filter == _MedFilter.supplement) {
        return i.category == MedCategory.supplement;
      }
      return true;
    }).toList();

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
      children: [
        Wrap(
          spacing: 8,
          children: _MedFilter.values
              .map(
                (f) => ChoiceChip(
                  label: Text(f.label),
                  selected: _filter == f,
                  onSelected: (_) => setState(() => _filter = f),
                ),
              )
              .toList(),
        ),
        const SizedBox(height: 12),
        if (filteredItems.isEmpty)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                children: [
                  Icon(
                    Icons.medication_liquid_outlined,
                    size: 42,
                    color: scheme.primary,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    items.isEmpty
                        ? 'No medications or supplements yet.'
                        : 'No items in this category.',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Add your meds or supplements once, then log dates in 1 tap and set optional reminders.',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 14),
                  FilledButton.icon(
                    onPressed: () => showMedItemEditorSheet(context, ref),
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: const Text('Add Med / Supplement'),
                  ),
                ],
              ),
            ),
          )
        else
          ...filteredItems.map((item) {
            final itemLogs = logs
                .where(
                  (l) =>
                      l.medItemId == item.id ||
                      (l.medItemId == null && l.medName == item.name),
                )
                .toList();
            final lastLog = itemLogs.isNotEmpty ? itemLogs.first : null;
            final takenToday = lastLog != null &&
                VitalFormatters.dateKey(lastLog.takenAt) == todayKey;

            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Card(
                child: InkWell(
                  borderRadius: BorderRadius.circular(18),
                  onTap: () => _showItemHistorySheet(item),
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              width: 40,
                              height: 40,
                              decoration: BoxDecoration(
                                color: (takenToday
                                        ? VitalColors.phaseWork
                                        : scheme.primary)
                                    .withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Icon(
                                item.category == MedCategory.medication
                                    ? Icons.medication_rounded
                                    : Icons.science_rounded,
                                color: takenToday
                                    ? VitalColors.phaseWork
                                    : scheme.primary,
                                size: 22,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    item.dosage.isNotEmpty
                                        ? '${item.name} • ${item.dosage}'
                                        : item.name,
                                    style: theme.textTheme.titleSmall?.copyWith(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    lastLog != null
                                        ? (takenToday
                                            ? 'Taken today at ${DateFormat('h:mm a').format(lastLog.takenAt)}'
                                            : 'Last taken ${VitalFormatters.dateTimeShort(lastLog.takenAt)}')
                                        : 'Not logged yet',
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: takenToday
                                          ? VitalColors.phaseWork
                                          : scheme.onSurfaceVariant,
                                      fontWeight: takenToday
                                          ? FontWeight.w600
                                          : FontWeight.normal,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            FilledButton.tonal(
                              onPressed: () async {
                                await ref.read(medLogsProvider.notifier).saveLog(
                                      MedLog(
                                        medItemId: item.id,
                                        medName: item.name,
                                        dosage: item.dosage,
                                        takenAt: DateTime.now(),
                                      ),
                                    );
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text('Logged ${item.name}'),
                                      duration: const Duration(seconds: 2),
                                    ),
                                  );
                                }
                              },
                              child: Text(takenToday ? '+1' : 'Take'),
                            ),
                            PopupMenuButton<String>(
                              tooltip: 'More options',
                              onSelected: (action) async {
                                if (action == 'log_date') {
                                  await _showLogMedDateSheet(
                                      context, ref, item);
                                } else if (action == 'edit') {
                                  await showMedItemEditorSheet(
                                    context,
                                    ref,
                                    existing: item,
                                  );
                                } else if (action == 'delete' &&
                                    item.id != null) {
                                  final ok =
                                      await _confirmDeleteMedItem(context, item);
                                  if (ok) {
                                    await ref
                                        .read(medItemsProvider.notifier)
                                        .deleteItem(item.id!);
                                  }
                                }
                              },
                              itemBuilder: (_) => const [
                                PopupMenuItem(
                                  value: 'log_date',
                                  child: Text('Log Custom Date'),
                                ),
                                PopupMenuItem(
                                  value: 'edit',
                                  child: Text('Edit'),
                                ),
                                PopupMenuItem(
                                  value: 'delete',
                                  child: Text('Delete'),
                                ),
                              ],
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            _MedTag(label: item.category.label),
                            _MedTag(label: item.cadence.label),
                            if (item.reminderEnabled)
                              _MedTag(
                                icon: Icons.notifications_active_outlined,
                                label: _reminderSummary(context, item),
                              ),
                            if (itemLogs.isNotEmpty)
                              _MedTag(label: '${itemLogs.length} logs'),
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
        Text(
          'Recent Intake Log (${logs.length})',
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        if (logs.isEmpty)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Center(
                child: Text(
                  'Your logged medication and supplement dates will appear here.',
                  style: theme.textTheme.bodySmall?.copyWith(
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
              itemCount: logs.length > 30 ? 30 : logs.length,
              separatorBuilder: (_, _) => const Divider(height: 1),
              itemBuilder: (context, idx) {
                final log = logs[idx];
                return ListTile(
                  dense: true,
                  leading: const Icon(
                    Icons.check_circle_rounded,
                    color: VitalColors.phaseWork,
                    size: 20,
                  ),
                  title: Text(
                    log.dosage.isNotEmpty
                        ? '${log.medName} (${log.dosage})'
                        : log.medName,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text(
                    [
                      DateFormat('EEE, MMM d, y • h:mm a').format(log.takenAt),
                      if (log.note.isNotEmpty) log.note,
                    ].join(' • '),
                  ),
                  trailing: IconButton(
                    icon: const Icon(Icons.delete_outline_rounded, size: 18),
                    onPressed: () {
                      if (log.id != null) {
                        ref.read(medLogsProvider.notifier).deleteLog(log.id!);
                      }
                    },
                  ),
                );
              },
            ),
          ),
      ],
    );
  }
}

class _MedTag extends StatelessWidget {
  final IconData? icon;
  final String label;

  const _MedTag({this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 12, color: scheme.primary),
            const SizedBox(width: 4),
          ],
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
