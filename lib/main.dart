import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:workmanager/workmanager.dart';
import 'core/theme/app_theme.dart';
import 'data/models/models.dart';
import 'features/dashboard/dashboard_screen.dart';
import 'features/fasting/fasting_screen.dart';
import 'features/food/food_screen.dart';
import 'features/timer/timer_screen.dart';
import 'features/weight/weight_screen.dart';
import 'providers/app_providers.dart';
import 'services/backup_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (!kIsWeb && Platform.isAndroid) {
    try {
      await Workmanager().initialize(backupWorkmanagerDispatcher);
    } catch (e) {
      debugPrint('Workmanager init note: $e');
    }
  }
  runApp(const ProviderScope(child: VitalLogApp()));
}

class VitalLogApp extends ConsumerWidget {
  const VitalLogApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider).valueOrNull ?? const AppSettings();
    return MaterialApp(
      title: 'VitalLog',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: settings.themeMode,
      home: const VitalLogShell(),
    );
  }
}

class VitalLogShell extends ConsumerWidget {
  const VitalLogShell({super.key});

  static const List<Widget> _screens = [
    DashboardScreen(),
    FoodScreen(),
    FastingScreen(),
    TimerScreen(),
    WeightScreen(),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final currentTab = ref.watch(selectedTabProvider);
    return Scaffold(
      body: IndexedStack(
        index: currentTab,
        children: _screens,
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: currentTab,
        onDestinationSelected: (index) {
          ref.read(selectedTabProvider.notifier).state = index;
        },
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.dashboard_outlined),
            selectedIcon: Icon(Icons.dashboard_rounded),
            label: 'Today',
          ),
          NavigationDestination(
            icon: Icon(Icons.restaurant_outlined),
            selectedIcon: Icon(Icons.restaurant_rounded),
            label: 'Food',
          ),
          NavigationDestination(
            icon: Icon(Icons.hourglass_empty_rounded),
            selectedIcon: Icon(Icons.hourglass_bottom_rounded),
            label: 'Fasting',
          ),
          NavigationDestination(
            icon: Icon(Icons.timer_outlined),
            selectedIcon: Icon(Icons.timer_rounded),
            label: 'Timer',
          ),
          NavigationDestination(
            icon: Icon(Icons.monitor_weight_outlined),
            selectedIcon: Icon(Icons.monitor_weight_rounded),
            label: 'Weight',
          ),
        ],
      ),
    );
  }
}
