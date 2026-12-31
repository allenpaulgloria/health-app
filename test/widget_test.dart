import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:health_app/data/db/app_database.dart';
import 'package:health_app/main.dart';
import 'package:health_app/providers/app_providers.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  testWidgets('VitalLog shell renders all 5 navigation tabs', (tester) async {
    final testDb = AppDatabase(
      customOpener: () async => databaseFactoryFfi.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(
          version: 1,
          onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
          onCreate: (db, _) => AppDatabase.createSchema(db),
        ),
      ),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(testDb),
        ],
        child: const VitalLogApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Big Boy'), findsOneWidget);
    expect(find.text('Today'), findsOneWidget);
    expect(find.text('Food'), findsOneWidget);
    expect(find.text('Fasting'), findsOneWidget);
    expect(find.text('Timer'), findsOneWidget);
    expect(find.text('Tracking'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('This Week'),
      200,
    );
    expect(find.text('This Week'), findsOneWidget);
    expect(find.text('How Is My Diet This Week?'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('Weight Loss Pace'),
      200,
    );
    expect(find.text('Weight Loss Pace'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('Made by Big Boy'),
      200,
    );
    expect(find.text('Made by Big Boy'), findsOneWidget);

    await tester.tap(find.text('Tracking'));
    await tester.pumpAndSettle();
    expect(find.text('Weight & Body'), findsOneWidget);
    expect(find.text('Meds'), findsOneWidget);

    await tester.tap(find.text('Timer'));
    await tester.pumpAndSettle();
    expect(find.text('Interval Workouts'), findsOneWidget);

    await testDb.close();
  });
}
