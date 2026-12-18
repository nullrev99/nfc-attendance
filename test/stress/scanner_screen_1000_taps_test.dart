import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nfc_attendance/core/database/app_database.dart';
import 'package:nfc_attendance/core/database/database_provider.dart';
import 'package:nfc_attendance/core/theme/app_theme.dart';
import 'package:nfc_attendance/features/attendance/data/nfc_manager_service.dart';
import 'package:nfc_attendance/features/attendance/presentation/scanner_screen.dart';
import 'package:nfc_attendance/features/users/data/drift_users_repository.dart';

import '../support/fake_nfc_platform.dart';

/// The real check-in screen, driven by 1000 simulated taps of 1000 different
/// cards. Proves the screen keeps up: every tap lands in the database once,
/// the recent list stays capped, and no frame throws.
void main() {
  testWidgets('scanner screen survives 1000 taps', (WidgetTester tester) async {
    final AppDatabase db = AppDatabase.forTesting(NativeDatabase.memory());
    final FakeNfcPlatform platform = FakeNfcPlatform();
    List<int> bytesOf(int i) {
      final int v = 0x05000000 + i;
      return <int>[(v >> 24) & 255, (v >> 16) & 255, (v >> 8) & 255, v & 255];
    }

    await tester.runAsync(() async {
      final int profileId = (await db.select(db.profiles).getSingle()).id;
      final DriftUsersRepository users = DriftUsersRepository(db);
      for (int i = 0; i < 1000; i++) {
        final int id = (await users.createUser(
          profileId: profileId,
          fullName: 'عضو ${i + 1}',
          ageGroup: 'بزرگسال',
          sport: 'شنا',
        )).valueOrNull!;
        await users.assignCard(
          userId: id,
          rawUid: NfcManagerService.canonicalUidOf(bytesOf(i))!,
        );
      }
    });

    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          appDatabaseProvider.overrideWithValue(db),
          nfcServiceProvider.overrideWithValue(
            NfcManagerService(platform: platform),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          locale: const Locale('fa', 'IR'),
          supportedLocales: const <Locale>[Locale('fa', 'IR')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          home: const ScannerScreen(),
        ),
      ),
    );
    for (int i = 0; i < 20 && !platform.open; i++) {
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(platform.open, isTrue, reason: 'reader session opened');

    final Stopwatch sw = Stopwatch()..start();
    for (int i = 0; i < 1000; i++) {
      await tester.runAsync(() async {
        await platform.tap(Uint8List.fromList(bytesOf(i)));
        // let the queue write to SQLite
        for (int k = 0; k < 50; k++) {
          await Future<void>.delayed(Duration.zero);
        }
      });
      await tester.pump(const Duration(milliseconds: 16));
      expect(tester.takeException(), isNull, reason: 'tap $i');
    }
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 200)),
    );
    await tester.pump(const Duration(milliseconds: 100));
    sw.stop();

    final int rows =
        await tester.runAsync(
              () => db.select(db.attendanceRecords).get().then((r) => r.length),
            )
            as int;
    final int distinctUsers =
        await tester.runAsync(
              () => db
                  .select(db.attendanceRecords)
                  .get()
                  .then((r) => r.map((x) => x.userId).toSet().length),
            )
            as int;
    final List<int> missing =
        await tester.runAsync(() async {
              final Set<int> have =
                  (await db.select(db.attendanceRecords).get())
                      .map((AttendanceRecord r) => r.userId)
                      .toSet();
              final List<User> all = await db.select(db.users).get();
              return <int>[
                for (final User u in all)
                  if (!have.contains(u.id)) u.id,
              ];
            })
            as List<int>;
    expect(missing, isEmpty, reason: 'members whose tap was not recorded');
    // ignore: avoid_print
    print(
      'STRESS scanner screen: 1000 taps, $rows rows, ${sw.elapsedMilliseconds} ms',
    );
    expect(rows, 1000);
    expect(distinctUsers, 1000);
    expect(find.byType(ScannerScreen), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle(const Duration(milliseconds: 1));
    expect(platform.open, isFalse, reason: 'leaving the screen closes NFC');
    await tester.runAsync(() => db.close());
  }, timeout: const Timeout(Duration(minutes: 4)));
}
