import 'package:material_ui/material_ui.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/theme/app_colors.dart';
import 'auth_scaffold.dart';

/// Shown for a split second while the stored PIN record is being read.
class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const AuthScaffold(
      showFooter: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          AuthHeader(title: AppConstants.appName),
          SizedBox(height: 32),
          SizedBox(
            width: 24,
            height: 24,
            child: CircularProgressIndicator(
              strokeWidth: 2.5,
              color: AppColors.primary,
            ),
          ),
        ],
      ),
    );
  }
}
