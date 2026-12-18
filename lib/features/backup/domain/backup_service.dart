import '../../../core/errors/result.dart';
import 'backup_entity.dart';

/// Contract for validated offline JSON backup, verification, and restore.
abstract interface class BackupService {
  /// Returns all local backup files sorted from newest to oldest.
  Future<Result<List<BackupFileInfo>>> listBackups();

  /// Exports every table to a validated JSON file in the backups folder.
  Future<Result<BackupFileInfo>> createBackup({String? prefix});

  /// Verifies the JSON structure, checksum, schema, and table relationships.
  Future<Result<bool>> verifyBackup(String backupPath);

  /// Creates a safety backup, then replaces all table rows in one transaction.
  Future<Result<void>> restoreBackup(String backupPath);

  /// Opens the OS share sheet for [backupPath] so staff can save an offline
  /// copy externally.
  Future<Result<void>> shareBackup(String backupPath);
}
