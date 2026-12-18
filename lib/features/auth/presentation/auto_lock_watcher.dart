import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/auth_state.dart';
import 'auth_providers.dart';

/// Re-locks the app when it stayed in the background longer than
/// [AuthPolicy.autoLockGrace]. Wrap the whole app with it.
class AutoLockWatcher extends ConsumerStatefulWidget {
  const AutoLockWatcher({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<AutoLockWatcher> createState() => _AutoLockWatcherState();
}

class _AutoLockWatcherState extends ConsumerState<AutoLockWatcher>
    with WidgetsBindingObserver {
  DateTime? _backgroundedAt;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.hidden:
      case AppLifecycleState.paused:
        _backgroundedAt ??= DateTime.now();
      case AppLifecycleState.resumed:
        final DateTime? since = _backgroundedAt;
        _backgroundedAt = null;
        if (since != null &&
            DateTime.now().difference(since) >= AuthPolicy.autoLockGrace) {
          ref.read(authControllerProvider.notifier).lock();
        }
      case AppLifecycleState.inactive:
      case AppLifecycleState.detached:
        break;
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
