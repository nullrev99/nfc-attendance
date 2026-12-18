import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/errors/failure.dart';
import '../../../core/errors/result.dart';
import '../../../core/utils/persian_format.dart';
import '../domain/excel_export_service.dart';
import '../domain/monthly_report_item.dart';
import 'form_template_writer.dart';

final Provider<ExcelExportService> excelExportServiceProvider =
    Provider<ExcelExportService>((ref) {
      return ExcelExportServiceImpl();
    });

typedef _ShareExcelFile =
    Future<void> Function(String filePath, String subject, String text);

/// Writes the month into the office's own form and opens the share sheet.
final class ExcelExportServiceImpl implements ExcelExportService {
  ExcelExportServiceImpl({
    Future<Directory> Function()? documentsDirectoryProvider,
    Future<void> Function(String filePath, String subject, String text)?
    shareFile,
    Future<List<int>> Function()? templateBytes,
    FormTemplateWriter writer = const FormTemplateWriter(),
  }) : _documentsDirectoryProvider =
           documentsDirectoryProvider ?? getApplicationDocumentsDirectory,
       _shareFile = shareFile ?? _shareXFiles,
       _templateBytes = templateBytes ?? _bundledTemplate,
       _writer = writer;

  static const String templateAsset = 'assets/excel/report_template.xlsx';

  final Future<Directory> Function() _documentsDirectoryProvider;
  final _ShareExcelFile _shareFile;
  final Future<List<int>> Function() _templateBytes;
  final FormTemplateWriter _writer;

  static Future<List<int>> _bundledTemplate() async {
    final ByteData data = await rootBundle.load(templateAsset);
    return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
  }

  static Future<void> _shareXFiles(
    String filePath,
    String subject,
    String text,
  ) async {
    await SharePlus.instance.share(
      ShareParams(
        files: <XFile>[XFile(filePath)],
        subject: subject,
        text: text,
      ),
    );
  }

  @override
  Future<Result<String>> exportAndShare({
    required MonthlyReport report,
    required String organizationName,
    ExcelExportMode mode = ExcelExportMode.full,
  }) {
    final JalaliMonth month = report.month;
    final bool blankForm = mode == ExcelExportMode.blank;
    return runGuarded(
      () async {
        final List<int> template = await _templateBytes();
        final FormTemplateWriter writer = _writer;
        // Off the UI thread: a 2,500-member month never freezes the screen.
        final Uint8List bytes = await Isolate.run(
          () => writer.write(report, template, blankForm: blankForm),
        );
        final Directory dir = await _documentsDirectoryProvider();
        final String flavor = blankForm ? 'BlankForm' : 'Report';
        final String fileName =
            '${AppConstants.excelFilePrefix}_${flavor}_'
            '${safeFileName(report.profileName)}_${month.fileSuffix}.xlsx';
        final String filePath = p.join(dir.path, fileName);
        // Write to a temp file first so a full disk never leaves a broken
        // file under the final name.
        final File tmp = File('$filePath.part');
        await tmp.writeAsBytes(bytes, flush: true);
        await tmp.rename(filePath);
        await _shareFile(
          filePath,
          blankForm
              ? 'فرم خام حضور و غیاب ${month.formattedLabel} - $organizationName'
              : 'گزارش حضور و غیاب ${month.formattedLabel} - $organizationName',
          blankForm
              ? 'فرم خام ماهانه حضور و غیاب ${month.formattedLabel} ($organizationName)'
              : 'گزارش ماهانه حضور و غیاب ${month.formattedLabel} ($organizationName)',
        );
        return filePath;
      },
      onError: (Object error, StackTrace stackTrace) {
        if (error is Failure) return error;
        if (error is FormCapacityException) {
          return ExportFailure(
            'در این ماه ${PersianFormat.digits(error.heldSessions)} جلسه برگزار '
            'شده، ولی فرم فقط ${PersianFormat.digits(FormTemplateWriter.sessionSlots)} '
            'ستون جلسه دارد. برنامه یا جلسات فوق‌العاده را بررسی کنید.',
            cause: error,
            stackTrace: stackTrace,
          );
        }
        if (error is FileSystemException) {
          return ExportFailure(
            'ذخیره‌ی فایل ممکن نشد؛ شاید حافظه‌ی گوشی پر است.',
            cause: error,
            stackTrace: stackTrace,
          );
        }
        return ExportFailure(
          'خطا در ساخت یا اشتراک‌گذاری فایل اکسل.',
          cause: error,
          stackTrace: stackTrace,
        );
      },
    );
  }

  /// A file name safe on Android and Windows.
  static String safeFileName(String profileName) {
    final String sanitized = profileName
        .trim()
        .replaceAll(RegExp(r'[<>:"/\\|?*\x00-\x1F]'), '_')
        .replaceAll(RegExp(r'[. ]+$'), '');
    if (sanitized.isEmpty) return 'Profile';
    return String.fromCharCodes(sanitized.runes.take(60));
  }
}
