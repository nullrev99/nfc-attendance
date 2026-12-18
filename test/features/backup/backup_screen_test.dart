import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nfc_attendance/core/errors/result.dart';
import 'package:nfc_attendance/features/backup/data/json_backup_service.dart';
import 'package:nfc_attendance/features/backup/domain/backup_entity.dart';
import 'package:nfc_attendance/features/backup/domain/backup_service.dart';
import 'package:nfc_attendance/features/backup/presentation/backup_screen.dart';

class _FakeBackupService extends Fake implements BackupService {
  _FakeBackupService(this.backups);

  final List<BackupFileInfo> backups;
  int restoreCalls = 0;
  String? restoredPath;

  @override
  Future<Result<List<BackupFileInfo>>> listBackups() async {
    return Result<List<BackupFileInfo>>.success(backups);
  }

  @override
  Future<Result<bool>> verifyBackup(String backupPath) async {
    return const Result<bool>.success(true);
  }

  @override
  Future<Result<void>> restoreBackup(String backupPath) async {
    restoreCalls++;
    restoredPath = backupPath;
    return const Result<void>.success(null);
  }
}

Future<_FakeBackupService> _pumpScreen(WidgetTester tester) async {
  final _FakeBackupService service = _FakeBackupService(<BackupFileInfo>[
    BackupFileInfo(
      path: '/backups/Backup_2026_11_27.json',
      fileName: 'Backup_2026_11_27.json',
      createdAt: DateTime(2026, 11, 27, 10),
      sizeBytes: 2048,
    ),
  ]);
  await tester.pumpWidget(
    ProviderScope(
      overrides: <Override>[backupServiceProvider.overrideWithValue(service)],
      child: const MaterialApp(home: BackupScreen()),
    ),
  );
  await tester.pumpAndSettle();
  return service;
}

void main() {
  testWidgets('shows JSON backup actions and local backups', (
    WidgetTester tester,
  ) async {
    await _pumpScreen(tester);

    expect(find.text('تهیه نسخه پشتیبان جدید'), findsOneWidget);
    expect(find.text('بازیابی از فایل روی دستگاه'), findsOneWidget);
    expect(find.textContaining('Backup_2026_11_27.json'), findsOneWidget);
  });

  testWidgets('cancel does not restore the selected backup', (
    WidgetTester tester,
  ) async {
    final _FakeBackupService service = await _pumpScreen(tester);
    await tester.tap(find.byIcon(Icons.restore_rounded));
    await tester.pumpAndSettle();

    expect(
      find.textContaining('تمام داده‌های فعلی پاک خواهند شد. آیا مطمئن هستید؟'),
      findsOneWidget,
    );
    await tester.tap(find.text('انصراف'));
    await tester.pumpAndSettle();

    expect(service.restoreCalls, 0);
  });

  testWidgets('confirmation restores and reports success', (
    WidgetTester tester,
  ) async {
    final _FakeBackupService service = await _pumpScreen(tester);
    await tester.tap(find.byIcon(Icons.restore_rounded));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'بازیابی'));
    await tester.pumpAndSettle();

    expect(service.restoreCalls, 1);
    expect(service.restoredPath, '/backups/Backup_2026_11_27.json');
    expect(
      find.text('بازیابی با موفقیت انجام شد و اطلاعات برنامه تازه شد.'),
      findsOneWidget,
    );
  });
}
