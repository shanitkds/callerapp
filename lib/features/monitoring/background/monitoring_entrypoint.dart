import 'package:flutter/widgets.dart';

import '../../../core/api/api_client.dart';
import '../../../core/config/app_config.dart';
import '../../../core/realtime/realtime_client.dart';
import '../../../core/storage/token_storage.dart';
import '../services/call_event_api.dart';
import '../services/call_event_outbox.dart';
import 'monitoring_host.dart';
import 'monitoring_worker.dart';

/// Started by `BackgroundEngine.kt` (through `monitoringEntrypoint` in
/// main.dart) in its own engine while monitoring is on, so calls are sent
/// even when the app's screens are closed.
///
/// This engine has its own copy of the API client (one Dio per engine). It
/// reads the same secure token storage as the app, and the refresh handling
/// in `AuthInterceptor` copes with either engine rotating the tokens.
Future<void> runMonitoringWorker() async {
  WidgetsFlutterBinding.ensureInitialized();
  final storage = TokenStorage();
  if (AppConfig.validate() != null) {
    await ChannelMonitoringHost().stopMonitoring('Monitoring stopped: the app is missing its server address.');
    return;
  }
  ApiClient.init(baseUrl: AppConfig.baseUrl, storage: storage);
  final api = CallEventApi();
  await MonitoringWorker(
    storage: storage,
    outbox: SqfliteCallEventOutbox(),
    api: api,
    host: ChannelMonitoringHost(),
    // The live connection: caller details pushed when a call is answered.
    realtime: RealtimeClient(uri: AppConfig.wsUri, storage: storage, refreshSession: api.checkSession),
  ).start();
}
