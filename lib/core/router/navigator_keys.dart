import 'package:flutter/widgets.dart';

/// Root navigator key shared by the router and the auth layer (which needs it
/// to close open dialogs / bottom sheets when the app locks).
final GlobalKey<NavigatorState> rootNavigatorKey = GlobalKey<NavigatorState>(
  debugLabel: 'root',
);
