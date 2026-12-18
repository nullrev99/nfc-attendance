import 'package:drift/native.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nfc_attendance/core/database/app_database.dart';
import 'package:nfc_attendance/core/database/database_provider.dart';
import 'package:nfc_attendance/features/profiles/presentation/active_profile_selector.dart';
import 'package:nfc_attendance/features/profiles/presentation/profiles_screen.dart';

void main() {
  late AppDatabase db;

  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
  });

  testWidgets('profile management creates a new profile', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[appDatabaseProvider.overrideWithValue(db)],
        child: const MaterialApp(home: ProfilesScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('پروفایل اصلی'), findsOneWidget);
    await tester.tap(find.text('پروفایل جدید'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), 'شعبه شمال');
    await tester.tap(find.widgetWithText(FilledButton, 'ساخت پروفایل'));
    await tester.pumpAndSettle();

    expect(find.text('شعبه شمال'), findsOneWidget);
    expect(await db.select(db.profiles).get(), hasLength(2));

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle(const Duration(milliseconds: 1));
    await tester.runAsync(() => db.close());
  });

  testWidgets('active profile selector persists the chosen profile', (
    WidgetTester tester,
  ) async {
    final int secondProfileId = await db
        .into(db.profiles)
        .insert(ProfilesCompanion.insert(name: 'شعبه جنوب'));
    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[appDatabaseProvider.overrideWithValue(db)],
        child: const MaterialApp(home: Scaffold(body: ActiveProfileSelector())),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('پروفایل اصلی'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.swap_horiz_rounded));
    await tester.pumpAndSettle();
    await tester.tap(find.text('شعبه جنوب'));
    await tester.pumpAndSettle();

    expect(find.text('شعبه جنوب'), findsOneWidget);
    final String selected =
        (await (db.select(db.appSettings)
                  ..where((row) => row.key.equals(SettingKeys.activeProfileId)))
                .getSingle())
            .value;
    expect(selected, secondProfileId.toString());

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle(const Duration(milliseconds: 1));
    await tester.runAsync(() => db.close());
  });
}
