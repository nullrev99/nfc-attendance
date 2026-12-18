import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/constants/app_constants.dart';
import 'core/router/app_router.dart';
import 'core/theme/app_theme.dart';
import 'features/auth/presentation/auto_lock_watcher.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  installErrorGuards();
  runApp(
    // Local database errors do not fix themselves by retrying; show them.
    ProviderScope(retry: (_, _) => null, child: const NfcAttendanceApp()),
  );
}

/// Keeps the app alive and quiet on unexpected errors.
///
/// In release builds nothing about an error is printed (errors can carry
/// names or card IDs), an uncaught async error never closes the app, and a
/// broken widget shows a short Persian note instead of a red screen.
@visibleForTesting
void installErrorGuards() {
  final FlutterExceptionHandler? previous = FlutterError.onError;
  FlutterError.onError = (FlutterErrorDetails details) {
    if (kDebugMode) previous?.call(details);
  };
  PlatformDispatcher.instance.onError = (Object error, StackTrace stack) {
    if (kDebugMode) debugPrint('Uncaught: $error');
    return true;
  };
  if (kReleaseMode) {
    ErrorWidget.builder = (FlutterErrorDetails _) => const Material(
      child: Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'این بخش درست نمایش داده نشد. به صفحه‌ی قبل برگردید.',
            textDirection: TextDirection.rtl,
            textAlign: TextAlign.center,
          ),
        ),
      ),
    );
  }
}

/// Root widget configuring RTL Persian localization, Material 3 theme, and
/// `go_router`.
class NfcAttendanceApp extends ConsumerWidget {
  const NfcAttendanceApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(appRouterProvider);

    return MaterialApp.router(
      title: AppConstants.appName,
      debugShowCheckedModeBanner: false,
      locale: const Locale('fa', 'IR'),
      supportedLocales: const <Locale>[Locale('fa', 'IR')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: AppTheme.lightTheme,
      routerConfig: router,
      builder: (BuildContext context, Widget? child) {
        return AutoLockWatcher(child: child ?? const SizedBox.shrink());
      },
    );
  }
}
