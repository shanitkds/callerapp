import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../shared/widgets/app_logo.dart';

/// Shown while the stored session is checked at startup. The router leaves
/// this screen as soon as the auth state is known.
class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AppLogo(),
            SizedBox(height: AppSpacing.xl),
            CircularProgressIndicator(),
          ],
        ),
      ),
    );
  }
}
