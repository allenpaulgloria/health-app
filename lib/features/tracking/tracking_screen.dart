import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../data/models/models.dart';
import '../../providers/app_providers.dart';
import '../weight/weight_screen.dart';
import 'body_fat_section.dart';
import 'meds_tab.dart';

class TrackingScreen extends ConsumerStatefulWidget {
  const TrackingScreen({super.key});

  @override
  ConsumerState<TrackingScreen> createState() => _TrackingScreenState();
}

class _TrackingScreenState extends ConsumerState<TrackingScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabCtrl;

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(length: 2, vsync: this);
    _tabCtrl.addListener(() {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tabCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider).valueOrNull ?? const AppSettings();
    final isWeightTab = _tabCtrl.index == 0;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Tracking'),
        actions: [
          if (isWeightTab)
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: ActionChip(
                label: Text(settings.weightUnit.name.toUpperCase()),
                onPressed: () {
                  final next = settings.weightUnit == WeightUnit.kg
                      ? WeightUnit.lbs
                      : WeightUnit.kg;
                  ref
                      .read(settingsProvider.notifier)
                      .updateSettings(settings.copyWith(weightUnit: next));
                },
              ),
            ),
        ],
        bottom: TabBar(
          controller: _tabCtrl,
          tabs: const [
            Tab(
              icon: Icon(Icons.monitor_weight_outlined, size: 18),
              text: 'Weight & Body',
            ),
            Tab(
              icon: Icon(Icons.medication_outlined, size: 18),
              text: 'Meds',
            ),
          ],
        ),
      ),
      floatingActionButton: isWeightTab
          ? FloatingActionButton.extended(
              onPressed: () => showWeightEntrySheet(context, ref),
              icon: const Icon(Icons.add_rounded),
              label: const Text('Log Weight'),
            )
          : FloatingActionButton.extended(
              onPressed: () => showMedItemEditorSheet(context, ref),
              icon: const Icon(Icons.add_rounded),
              label: const Text('Add Med / Supp'),
            ),
      body: TabBarView(
        controller: _tabCtrl,
        children: const [
          WeightAndBodyTab(),
          MedsTab(),
        ],
      ),
    );
  }
}

class WeightAndBodyTab extends StatelessWidget {
  const WeightAndBodyTab({super.key});

  @override
  Widget build(BuildContext context) {
    return const WeightBodyContent(
      trailingSection: Padding(
        padding: EdgeInsets.only(top: 24),
        child: BodyFatSection(),
      ),
    );
  }
}
