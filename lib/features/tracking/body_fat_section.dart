import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/navy_body_fat.dart';
import '../../data/models/models.dart';
import '../../providers/app_providers.dart';

Future<void> showBodyFatCalculatorSheet(
  BuildContext context,
  WidgetRef ref, {
  BodyFatLog? existing,
}) async {
  final settings = ref.read(settingsProvider).valueOrNull ?? const AppSettings();
  final weightLogs = ref.read(weightLogsProvider).valueOrNull ?? const <WeightLog>[];
  final latestWeightKg = weightLogs.isNotEmpty ? weightLogs.first.weightKg : null;
  final unit = settings.measurementUnit;

  String fmt(double? cm) =>
      cm != null ? BodyFatLog.fromCm(cm, unit).toStringAsFixed(1) : '';

  final heightCtrl = TextEditingController(
    text: fmt(existing?.heightCm ?? settings.heightCm),
  );
  final neckCtrl = TextEditingController(text: fmt(existing?.neckCm));
  final waistCtrl = TextEditingController(text: fmt(existing?.waistCm));
  final noteCtrl = TextEditingController(text: existing?.note ?? '');
  DateTime selectedDateTime = existing?.loggedAt ?? DateTime.now();

  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setModalState) {
        final hRaw = double.tryParse(heightCtrl.text.trim());
        final nRaw = double.tryParse(neckCtrl.text.trim());
        final wRaw = double.tryParse(waistCtrl.text.trim());

        final NavyBodyFatResult? preview =
            (hRaw != null && nRaw != null && wRaw != null)
                ? NavyBodyFatCalculator.calculateMale(
                    heightCm: BodyFatLog.toCm(hRaw, unit),
                    neckCm: BodyFatLog.toCm(nRaw, unit),
                    waistCm: BodyFatLog.toCm(wRaw, unit),
                    weightKg: latestWeightKg,
                  )
                : null;

        final theme = Theme.of(ctx);
        final scheme = theme.colorScheme;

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
                      ? 'U.S. Navy Body Fat Calculator'
                      : 'Edit Body Fat Entry',
                  style: theme.textTheme.titleLarge
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 4),
                Text(
                  'Male formula • Measure neck below larynx and waist at navel (${unit.label}).',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: neckCtrl,
                        autofocus: existing == null && settings.heightCm != null,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: InputDecoration(
                          labelText: 'Neck (${unit.label})',
                          hintText: unit == MeasurementUnit.cm ? '38.0' : '15.0',
                        ),
                        onChanged: (_) => setModalState(() {}),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: waistCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: InputDecoration(
                          labelText: 'Waist (${unit.label})',
                          hintText: unit == MeasurementUnit.cm ? '90.0' : '35.5',
                        ),
                        onChanged: (_) => setModalState(() {}),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: heightCtrl,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: InputDecoration(
                    labelText: 'Height (${unit.label}) — saved for next time',
                    hintText: unit == MeasurementUnit.cm ? '175.0' : '69.0',
                  ),
                  onChanged: (_) => setModalState(() {}),
                ),
                const SizedBox(height: 14),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: scheme.primaryContainer.withValues(alpha: 0.45),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: preview == null
                      ? Text(
                          'Enter valid Neck, Waist (larger than neck), and Height to calculate.',
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        )
                      : Column(
                          children: [
                            Text(
                              '${preview.bodyFatPct.toStringAsFixed(1)}% Body Fat',
                              style: theme.textTheme.headlineSmall?.copyWith(
                                fontWeight: FontWeight.w800,
                                color: scheme.primary,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              preview.category,
                              style: theme.textTheme.labelLarge?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            if (preview.fatMassKg != null &&
                                preview.leanMassKg != null) ...[
                              const SizedBox(height: 6),
                              Text(
                                'Fat: ${VitalFormatters.weightValue(preview.fatMassKg!, settings.weightUnit)}  •  '
                                'Lean: ${VitalFormatters.weightValue(preview.leanMassKg!, settings.weightUnit)}',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ],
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
                            lastDate:
                                DateTime.now().add(const Duration(days: 1)),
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
                        label:
                            Text(DateFormat('MMM d, y').format(selectedDateTime)),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: noteCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Note',
                          hintText: 'Optional',
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: preview == null
                        ? null
                        : () async {
                            final heightCm = BodyFatLog.toCm(hRaw!, unit);
                            final neckCm = BodyFatLog.toCm(nRaw!, unit);
                            final waistCm = BodyFatLog.toCm(wRaw!, unit);

                            // Save height for future calculations
                            if (settings.heightCm != heightCm) {
                              await ref
                                  .read(settingsProvider.notifier)
                                  .updateSettings(
                                    settings.copyWith(heightCm: heightCm),
                                  );
                            }

                            await ref.read(bodyFatLogsProvider.notifier).saveLog(
                                  BodyFatLog(
                                    id: existing?.id,
                                    neckCm: neckCm,
                                    waistCm: waistCm,
                                    heightCm: heightCm,
                                    bodyFatPct: preview.bodyFatPct,
                                    loggedAt: selectedDateTime,
                                    note: noteCtrl.text.trim(),
                                  ),
                                );
                            if (ctx.mounted) Navigator.pop(ctx);
                          },
                    child: Text(
                      existing == null ? 'Save Body Fat Entry' : 'Update Entry',
                    ),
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

class BodyFatSection extends ConsumerWidget {
  const BodyFatSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final settings = ref.watch(settingsProvider).valueOrNull ?? const AppSettings();
    final logs = ref.watch(bodyFatLogsProvider).valueOrNull ?? const <BodyFatLog>[];
    final weightLogs = ref.watch(weightLogsProvider).valueOrNull ?? const <WeightLog>[];
    final latestWeightKg = weightLogs.isNotEmpty ? weightLogs.first.weightKg : null;
    final unit = settings.measurementUnit;
    final latest = logs.isNotEmpty ? logs.first : null;

    final latestDetail = latest != null
        ? NavyBodyFatCalculator.calculateMale(
            neckCm: latest.neckCm,
            waistCm: latest.waistCm,
            heightCm: latest.heightCm,
            weightKg: latestWeightKg,
          )
        : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'U.S. Navy Body Fat',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            Row(
              children: [
                ActionChip(
                  label: Text(unit.label.toUpperCase()),
                  visualDensity: VisualDensity.compact,
                  onPressed: () {
                    final next = unit == MeasurementUnit.cm
                        ? MeasurementUnit.inches
                        : MeasurementUnit.cm;
                    ref.read(settingsProvider.notifier).updateSettings(
                          settings.copyWith(measurementUnit: next),
                        );
                  },
                ),
                const SizedBox(width: 8),
                FilledButton.tonalIcon(
                  onPressed: () => showBodyFatCalculatorSheet(context, ref),
                  icon: const Icon(Icons.calculate_outlined, size: 18),
                  label: const Text('Calculate'),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 10),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: latest == null
                ? Column(
                    children: [
                      Icon(
                        Icons.straighten_rounded,
                        size: 36,
                        color: scheme.primary,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Estimate your Body Fat % using the Male U.S. Navy formula (Neck, Waist, and Height).',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 12),
                      FilledButton.icon(
                        onPressed: () =>
                            showBodyFatCalculatorSheet(context, ref),
                        icon: const Icon(Icons.add_rounded, size: 18),
                        label: const Text('Log Body Fat'),
                      ),
                    ],
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${latest.bodyFatPct.toStringAsFixed(1)}%',
                                style: theme.textTheme.headlineMedium?.copyWith(
                                  fontWeight: FontWeight.w800,
                                  color: scheme.primary,
                                ),
                              ),
                              Text(
                                '${NavyBodyFatCalculator.categoryForMale(latest.bodyFatPct)} • '
                                'Neck ${BodyFatLog.fromCm(latest.neckCm, unit).toStringAsFixed(1)}${unit.label} / '
                                'Waist ${BodyFatLog.fromCm(latest.waistCm, unit).toStringAsFixed(1)}${unit.label}',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                          if (latestDetail?.leanMassKg != null &&
                              latestDetail?.fatMassKg != null)
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Text(
                                  'Lean: ${VitalFormatters.weightValue(latestDetail!.leanMassKg!, settings.weightUnit)}',
                                  style: theme.textTheme.labelMedium?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                Text(
                                  'Fat: ${VitalFormatters.weightValue(latestDetail.fatMassKg!, settings.weightUnit)}',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: scheme.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                        ],
                      ),
                      if (logs.length >= 2) ...[
                        const SizedBox(height: 16),
                        SizedBox(
                          height: 150,
                          child: _BodyFatTrendChart(logs: logs),
                        ),
                      ],
                    ],
                  ),
          ),
        ),
        if (logs.isNotEmpty) ...[
          const SizedBox(height: 10),
          Card(
            child: ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: logs.length,
              separatorBuilder: (_, _) => const Divider(height: 1),
              itemBuilder: (context, idx) {
                final item = logs[idx];
                return ListTile(
                  dense: true,
                  onTap: () => showBodyFatCalculatorSheet(
                    context,
                    ref,
                    existing: item,
                  ),
                  title: Text(
                    '${item.bodyFatPct.toStringAsFixed(1)}% (${NavyBodyFatCalculator.categoryForMale(item.bodyFatPct)})',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: Text(
                    '${DateFormat('MMM d, y').format(item.loggedAt)} • '
                    'Neck ${BodyFatLog.fromCm(item.neckCm, unit).toStringAsFixed(1)}${unit.label}, '
                    'Waist ${BodyFatLog.fromCm(item.waistCm, unit).toStringAsFixed(1)}${unit.label}'
                    '${item.note.isNotEmpty ? ' • ${item.note}' : ''}',
                  ),
                  trailing: IconButton(
                    icon: const Icon(Icons.delete_outline_rounded, size: 18),
                    onPressed: () {
                      if (item.id != null) {
                        ref
                            .read(bodyFatLogsProvider.notifier)
                            .deleteLog(item.id!);
                      }
                    },
                  ),
                );
              },
            ),
          ),
        ],
      ],
    );
  }
}

class _BodyFatTrendChart extends StatelessWidget {
  final List<BodyFatLog> logs;
  const _BodyFatTrendChart({required this.logs});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final sorted = [...logs]..sort((a, b) => a.loggedAt.compareTo(b.loggedAt));
    final spots = <FlSpot>[];
    double minY = double.infinity;
    double maxY = double.negativeInfinity;

    for (int i = 0; i < sorted.length; i++) {
      final y = sorted[i].bodyFatPct;
      spots.add(FlSpot(i.toDouble(), y));
      if (y < minY) minY = y;
      if (y > maxY) maxY = y;
    }
    final pad = ((maxY - minY) * 0.25).clamp(1.5, 6.0);

    return LineChart(
      LineChartData(
        minY: (minY - pad).floorToDouble().clamp(0, 60),
        maxY: (maxY + pad).ceilToDouble().clamp(5, 65),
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
              reservedSize: 38,
              getTitlesWidget: (v, _) => Text(
                '${v.toStringAsFixed(0)}%',
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
              ),
            ),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              interval: sorted.length > 5 ? (sorted.length / 4).ceilToDouble() : 1,
              getTitlesWidget: (val, _) {
                final idx = val.round();
                if (idx < 0 || idx >= sorted.length) return const SizedBox();
                return Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    DateFormat('M/d').format(sorted[idx].loggedAt),
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                  ),
                );
              },
            ),
          ),
        ),
        lineBarsData: [
          LineChartBarData(
            spots: spots,
            isCurved: true,
            color: VitalColors.fasting,
            barWidth: 2.5,
            dotData: FlDotData(show: sorted.length <= 30),
            belowBarData: BarAreaData(
              show: true,
              color: VitalColors.fasting.withValues(alpha: 0.1),
            ),
          ),
        ],
      ),
    );
  }
}
