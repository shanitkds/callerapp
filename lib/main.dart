import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'app.dart';
import 'app_services.dart';
import 'core/api/api_client.dart';
import 'core/config/app_config.dart';
import 'core/storage/token_storage.dart';
import 'features/auth/providers/auth_provider.dart';
import 'features/auth/services/auth_service.dart';
import 'features/monitoring/background/monitoring_entrypoint.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();

  final configError = AppConfig.validate();
  if (configError != null) {
    runApp(ConfigErrorApp(message: configError));
    return;
  }

  final storage = TokenStorage();
  ApiClient.init(
    baseUrl: AppConfig.baseUrl,
    storage: storage,
    enableLogging: kDebugMode && AppConfig.isDev,
  );

  final services = AppServices(auth: AuthService(storage));
  final auth = AuthProvider(services.auth, beforeSignOut: services.stopMonitoring)..restoreSession();
  runApp(CallerApp(services: services, auth: auth));
}

/// Entry point of the background engine that the monitoring service starts
/// (`BackgroundEngine.kt`). It must live in main.dart and keep this pragma.
@pragma('vm:entry-point')
Future<void> monitoringEntrypoint() => runMonitoringWorker();
