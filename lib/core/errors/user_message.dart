import 'failure.dart';

/// A Persian message that is safe to show: a [Failure]'s own text, or a
/// generic line. Never `toString()` of a raw exception, which can hold
/// names, card IDs or file paths.
String userMessageOf(Object error) {
  if (error is Failure) return error.message;
  return 'خطای غیرمنتظره رخ داد. صفحه را ببندید و دوباره باز کنید؛ اگر تکرار شد برنامه را دوباره اجرا کنید.';
}
