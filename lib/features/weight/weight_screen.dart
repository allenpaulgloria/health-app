import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../data/models/models.dart';
import '../../providers/app_providers.dart';

enum _WeightRange {
  d7('7D', 7),
  d30('30D', 30),
  d90('90D', 90),
  all('All', null);

  const _WeightRange(this.label, this.days);
  final String label;
  final int? days;
}

Future<void> showWeightEntrySheet(
  BuildContext context,
  WidgetRef ref, {
  WeightLog? existing,
}) async {
  final settings = ref.read(settingsProvider).valueOrNull ?? const AppSettings();
  final unit = settings.weightUnit;
  final initialVal = existing != null
      ? existing.displayWeight(unit).toStringAsFixed(1)
      : '';
  final weightCtrl = TextEditingController(text: initialVal);
  final noteCtrl = TextEditingController(text: existing?.note ?? '');
  DateTime selectedDateTime = existing?.loggedAt ?? DateTime.now();

  await showModalBottomSheet<void>(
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
                existing == null ? 'Log Weight' : 'Edit Weigh-In',
                style: Theme.of(ctx)
                    .textTheme
                    .titleLarge
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: weightCtrl,
                autofocus: true,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(
                  labelText: 'Weight (${unit.name})',
                  hintText: unit == WeightUnit.kg ? 'e.g. 72.4' : 'e.g. 159.5',
                  prefixIcon: const Icon(Icons.monitor_weight_outlined),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () async {
                        final picked = await showDatePicker(
                          context: ctx,
                          initialDate: selectedDateTime,
                          firstDate: DateTime(2015),
                          lastDate: DateTime.now().add(const Duration(days: 1)),
                        );
                        if (picked != null) {
                          setModalState(() {
                            selectedDateTime = DateTime(
                              picked.year,
                              picked.month,
                              picked.day,
                              selectedDateTime.hour,
                              selectedDateTime.minute,
                            );
                          });
                        }
                      },
                      icon: const Icon(Icons.calendar_today_rounded, size: 16),
                      label: Text(DateFormat('MMM d, y').format(selectedDateTime)),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () async {
                        final picked = await showTimePicker(
                          context: ctx,
                          initialTime: TimeOfDay.fromDateTime(selectedDateTime),
                        );
                        if (picked != null) {
                          setModalState(() {
                            selectedDateTime = DateTime(
                              selectedDateTime.year,
                              selectedDateTime.month,
                              selectedDateTime.day,
                              picked.hour,
                              picked.minute,
                            );
                          });
                        }
                      },
                      icon: const Icon(Icons.access_time_rounded, size: 16),
                      label: Text(DateFormat('h:mm a').format(selectedDateTime)),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: noteCtrl,
                decoration: const InputDecoration(
                  labelText: 'Note (optional)',
                  hintText: 'e.g. Morning fasted',
                ),
              ),
              const SizedBox(height: 18),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () async {
                    final parsed = double.tryParse(weightCtrl.text.trim());
                    if (parsed == null || parsed <= 0 || parsed > 1000) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Enter a valid weight.')),
                      );
                      return;
                    }
                    final kg = WeightLog.toKg(parsed, unit);
                    await ref.read(weightLogsProvider.notifier).saveLog(
                          WeightLog(
                            id: existing?.id,
                            weightKg: kg,
                            loggedAt: selectedDateTime,
                            note: noteCtrl.text.trim(),
                          ),
                        );
                    if (ctx.mounted) Navigator.pop(ctx);
                  },
                  child: Text(existing == null ? 'Save Weigh-In' : 'Update'),
                ),
              ),
            ],
          ),
        );
      },
    ),
  );
}

class WeightScreen extends ConsumerWidget {
  const WeightScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider).valueOrNull ?? const AppSettings();
    final unit = settings.weightUnit;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Weight'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: ActionChip(
              label: Text(unit.name.toUpperCase()),
              onPressed: () {
                final next =
                    unit == WeightUnit.kg ? WeightUnit.lbs : WeightUnit.kg;
                ref
                    .read(settingsProvider.notifier)
                    .updateSettings(settings.copyWith(weightUnit: next));
              },
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => showWeightEntrySheet(context, ref),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Log Weight'),
      ),
      body: const WeightBodyContent(),
    );
  }
}

class WeightBodyContent extends ConsumerStatefulWidget {
  final Widget? trailingSection;
  const WeightBodyContent({super.key, this.trailingSection});

  @override
  ConsumerState<WeightBodyContent> createState() => _WeightBodyContentState();
}

class _WeightBodyContentState extends ConsumerState<WeightBodyContent> {
  _WeightRange _range = _WeightRange.d30;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final settings = ref.watch(settingsProvider).valueOrNull ?? const AppSettings();
    final logsAsync = ref.watch(weightLogsProvider);
    final logs = logsAsync.valueOrNull ?? const <WeightLog>[];
    final unit = settings.weightUnit;

    final latest = logs.isNotEmpty ? logs.first : null;
    final delta7 = WeightAnalytics.deltaOverDays(logs, 7);
    final delta30 = WeightAnalytics.deltaOverDays(logs, 30);
    final allTrend = WeightAnalytics.computeMovingAverage(logs);

    final filteredTrend = _range.days == null
        ? allTrend
        : allTrend.where((pt) {
            final cutoff = DateTime.now().subtract(Duration(days: _range.days!));
            return !pt.log.loggedAt.isBefore(cutoff);
          }).toList();

    return ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
        children: [
          // ---- Top Stats ----
          Row(
            children: [
              Expanded(
                child: _WeightStatTile(
                  label: 'Current',
                  value: latest != null
                      ? VitalFormatters.weightValue(latest.weightKg, unit)
                      : '—',
                  highlight: true,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _WeightStatTile(
                  label: '7-Day',
                  value: delta7 != null
                      ? VitalFormatters.weightDelta(delta7, unit)
                      : '—',
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _WeightStatTile(
                  label: settings.goalWeightKg != null ? 'To Goal' : '30-Day',
                  value: settings.goalWeightKg != null && latest != null
                      ? VitalFormatters.weightDelta(
                          latest.weightKg - settings.goalWeightKg!,
                          unit,
                        )
                      : (delta30 != null
                          ? VitalFormatters.weightDelta(delta30, unit)
                          : '—'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // ---- Chart Card ----
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Actual vs. 7-Day Trend',
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Row(
                        children: [
                          _LegendDot(color: scheme.primary, label: 'Actual'),
                          const SizedBox(width: 10),
                          const _LegendDot(
                            color: VitalColors.carbs,
                            label: '7d Avg',
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 6,
                    children: _WeightRange.values
                        .map(
                          (r) => ChoiceChip(
                            label: Text(r.label),
                            selected: _range == r,
                            visualDensity: VisualDensity.compact,
                            onSelected: (_) => setState(() => _range = r),
                          ),
                        )
                        .toList(),
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    height: 210,
                    child: filteredTrend.isEmpty
                        ? Center(
                            child: Text(
                              'Add weigh-ins to view your actual logs and trend curve.',
                              textAlign: TextAlign.center,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          )
                        : _WeightLineChart(
                            points: filteredTrend,
                            unit: unit,
                            goalKg: settings.goalWeightKg,
                          ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),

          // ---- Raw Weigh-In History ----
          Text(
            'Weigh-In History (${logs.length})',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 10),
          if (logs.isEmpty)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  children: [
                    Icon(
                      Icons.monitor_weight_outlined,
                      size: 40,
                      color: scheme.onSurfaceVariant,
                    ),
                    const SizedBox(height: 8),
                    const Text('No weigh-ins recorded yet.'),
                  ],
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
                  final prev = idx + 1 < logs.length ? logs[idx + 1] : null;
                  final stepDelta = prev != null ? log.weightKg - prev.weightKg : null;
                  return ListTile(
                    onTap: () => showWeightEntrySheet(context, ref, existing: log),
                    title: Row(
                      children: [
                        Text(
                          VitalFormatters.weightValue(log.weightKg, unit),
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        if (stepDelta != null) ...[
                          const SizedBox(width: 8),
                          Text(
                            VitalFormatters.weightDelta(stepDelta, unit),
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: stepDelta <= 0
                                  ? VitalColors.phaseWork
                                  : VitalColors.fat,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ],
                    ),
                    subtitle: Text(
                      [
                        VitalFormatters.dateTimeShort(log.loggedAt),
                        if (log.note.isNotEmpty) log.note,
                      ].join(' • '),
                    ),
                    trailing: IconButton(
                      icon: const Icon(Icons.delete_outline_rounded, size: 20),
                      onPressed: () {
                        if (log.id != null) {
                          ref.read(weightLogsProvider.notifier).deleteLog(log.id!);
                        }
                      },
                    ),
                  );
                },
              ),
            ),
          if (widget.trailingSection != null) widget.trailingSection!,
        ],
      );
  }
}

class _WeightStatTile extends StatelessWidget {
  final String label;
  final String value;
  final bool highlight;

  const _WeightStatTile({
    required this.label,
    required this.value,
    this.highlight = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Card(
      color: highlight ? scheme.primaryContainer.withValues(alpha: 0.45) : null,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: theme.textTheme.labelSmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              value,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}

class _LegendDot extends StatelessWidget {
  final Color color;
  final String label;

  const _LegendDot({required this.color, required this.label});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 4),
        Text(label, style: Theme.of(context).textTheme.labelSmall),
      ],
    );
  }
}

class _WeightLineChart extends StatelessWidget {
  final List<WeightTrendPoint> points;
  final WeightUnit unit;
  final double? goalKg;

  const _WeightLineChart({
    required this.points,
    required this.unit,
    this.goalKg,
  });

  double _convert(double kg) =>
      unit == WeightUnit.lbs ? kg * 2.2046226218 : kg;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final actualSpots = <FlSpot>[];
    final avgSpots = <FlSpot>[];

    double minY = double.infinity;
    double maxY = double.negativeInfinity;

    for (int i = 0; i < points.length; i++) {
      final yActual = _convert(points[i].log.weightKg);
      final yAvg = _convert(points[i].movingAverageKg);
      actualSpots.add(FlSpot(i.toDouble(), yActual));
      avgSpots.add(FlSpot(i.toDouble(), yAvg));
      if (yActual < minY) minY = yActual;
      if (yActual > maxY) maxY = yActual;
      if (yAvg < minY) minY = yAvg;
      if (yAvg > maxY) maxY = yAvg;
    }

    final goalY = goalKg != null ? _convert(goalKg!) : null;
    if (goalY != null) {
      if (goalY < minY) minY = goalY;
      if (goalY > maxY) maxY = goalY;
    }

    final pad = ((maxY - minY) * 0.2).clamp(1.0, 10.0);

    return LineChart(
      LineChartData(
        minY: (minY - pad).floorToDouble(),
        maxY: (maxY + pad).ceilToDouble(),
        gridData: FlGridData(
          show: true,
          drawVerticalLine: false,
          getDrawingHorizontalLine: (_) => FlLine(
            color: scheme.outlineVariant.withValues(alpha: 0.35),
            strokeWidth: 1,
          ),
        ),
        borderData: FlBorderData(show: false),
        titlesData: FlTitlesData(
          topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          rightTitles:
              const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 44,
              getTitlesWidget: (val, _) => Text(
                val.toStringAsFixed(0),
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
              ),
            ),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              interval: points.length > 5 ? (points.length / 4).ceilToDouble() : 1,
              getTitlesWidget: (val, _) {
                final idx = val.round();
                if (idx < 0 || idx >= points.length) return const SizedBox();
                return Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    DateFormat('M/d').format(points[idx].log.loggedAt),
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                  ),
                );
              },
            ),
          ),
        ),
        extraLinesData: ExtraLinesData(
          horizontalLines: [
            if (goalY != null)
              HorizontalLine(
                y: goalY,
                color: VitalColors.phaseWork.withValues(alpha: 0.7),
                strokeWidth: 1.5,
                dashArray: [6, 4],
                label: HorizontalLineLabel(
                  show: true,
                  alignment: Alignment.topRight,
                  labelResolver: (_) => 'Goal ${goalY.toStringAsFixed(1)}',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: VitalColors.phaseWork,
                  ),
                ),
              ),
          ],
        ),
        lineBarsData: [
          LineChartBarData(
            spots: actualSpots,
            isCurved: false,
            color: scheme.primary,
            barWidth: 2.2,
            dotData: FlDotData(show: points.length <= 40),
            belowBarData: BarAreaData(
              show: true,
              color: scheme.primary.withValues(alpha: 0.08),
            ),
          ),
          LineChartBarData(
            spots: avgSpots,
            isCurved: true,
            color: VitalColors.carbs,
            barWidth: 2.8,
            dotData: const FlDotData(show: false),
          ),
        ],
      ),
    );
  }
}
