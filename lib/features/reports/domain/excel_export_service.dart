import '../../../core/errors/result.dart';
import '../domain/monthly_report_item.dart';

/// Which flavour of the monthly form to write.
enum ExcelExportMode {
  /// The filled form: every settled session has «ح» / «غ» / blank per member.
  full,

  /// The same form with the roster, dates and header, but every session mark
  /// left empty for manual filling (the totals formulas stay live).
  blank,
}

/// Contract for generating and sharing monthly Excel attendance reports.
abstract interface class ExcelExportService {
  /// Builds the monthly `.xlsx` form in the documents directory, opens the OS
  /// share sheet, and returns the saved file path.
  ///
  /// [mode] selects the filled form ([ExcelExportMode.full]) or the blank
  /// form ([ExcelExportMode.blank]).
  Future<Result<String>> exportAndShare({
    required MonthlyReport report,
    required String organizationName,
    ExcelExportMode mode = ExcelExportMode.full,
  });
}
