import 'package:drift/native.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nfc_attendance/core/database/app_database.dart';
import 'package:nfc_attendance/core/database/database_provider.dart';
import 'package:nfc_attendance/features/users/data/drift_users_repository.dart';
import 'package:nfc_attendance/features/users/presentation/users_list_screen.dart';

void main() {
  late AppDatabase db;

  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
  });

  testWidgets('filters users after a 300 millisecond search debounce', (
    WidgetTester tester,
  ) async {
    final DriftUsersRepository usersRepo = DriftUsersRepository(db);
    final int profileId = (await db.select(db.profiles).getSingle()).id;
    await usersRepo.createUser(
      profileId: profileId,
      fullName: 'علی رضایی',
      ageGroup: 'جوان',
      sport: 'فوتبال',
    );
    await usersRepo.createUser(
      profileId: profileId,
      fullName: 'رضا احمدی',
      ageGroup: 'جوان',
      sport: 'والیبال',
    );
    await _pumpScreen(tester, db);

    expect(find.text('علی رضایی'), findsOneWidget);
    expect(find.text('رضا احمدی'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'علی');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 299));

    expect(find.text('علی رضایی'), findsOneWidget);
    expect(find.text('رضا احمدی'), findsOneWidget);
    expect(find.byIcon(Icons.close_rounded), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 1));
    await tester.pumpAndSettle();

    expect(find.text('علی رضایی'), findsOneWidget);
    expect(find.text('رضا احمدی'), findsNothing);
    await _closeScreen(tester, db);
  });

  testWidgets(
    'long press records a manual attendance entry after confirmation',
    (WidgetTester tester) async {
      final DriftUsersRepository usersRepo = DriftUsersRepository(db);
      final int profileId = (await db.select(db.profiles).getSingle()).id;
      final int userId = (await usersRepo.createUser(
        profileId: profileId,
        fullName: 'مهدی نوری',
        ageGroup: 'بزرگسال',
        sport: 'شنا',
      )).valueOrNull!;
      await usersRepo.assignCard(userId: userId, rawUid: '12:34:56:78');
      await _pumpScreen(tester, db);

      await tester.longPress(find.text('مهدی نوری'));
      await tester.pumpAndSettle();
      expect(find.text('ثبت حضور دستی'), findsOneWidget);
      expect(find.textContaining('مهدی نوری'), findsWidgets);

      await tester.tap(find.widgetWithText(FilledButton, 'ثبت حضور'));
      await tester.pumpAndSettle();

      final attendance = (await db.select(db.attendanceRecords).get()).single;
      expect(attendance.userId, userId);
      expect(attendance.profileId, profileId);
      expect(attendance.isManualEntry, isTrue);
      expect(find.text('حضور دستی برای امروز ثبت شد.'), findsOneWidget);
      await _closeScreen(tester, db);
    },
  );
}

Future<void> _pumpScreen(WidgetTester tester, AppDatabase db) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: <Override>[appDatabaseProvider.overrideWithValue(db)],
      child: const MaterialApp(home: UsersListScreen()),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _closeScreen(WidgetTester tester, AppDatabase db) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pumpAndSettle(const Duration(milliseconds: 1));
  await tester.runAsync(() => db.close());
}
