import 'package:app/core/config/app_config.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('release builds need https; debug builds also accept http', () {
    final http = Uri.parse('http://192.168.1.20:8000/api');
    final https = Uri.parse('https://calls.example.com/api');
    expect(AppConfig.checkScheme(https, isRelease: true), isNull);
    expect(AppConfig.checkScheme(https, isRelease: false), isNull);
    expect(AppConfig.checkScheme(http, isRelease: false), isNull);
    expect(AppConfig.checkScheme(http, isRelease: true), contains('https://'));
    expect(AppConfig.checkScheme(Uri.parse('ftp://x/api'), isRelease: false), isNotNull);
  });

  test('the WebSocket address comes from the API address', () {
    expect(AppConfig.deriveWsUri('http://10.0.2.2:8000/api', '').toString(), 'ws://10.0.2.2:8000/ws/calls/');
    expect(AppConfig.deriveWsUri('https://calls.example.com/api/', '').toString(), 'wss://calls.example.com/ws/calls/');
    expect(AppConfig.deriveWsUri('https://example.com/caller/api', '').toString(), 'wss://example.com/caller/ws/calls/');
    expect(AppConfig.deriveWsUri('http://x/api', 'wss://live.example.com/ws/calls/').toString(),
        'wss://live.example.com/ws/calls/');
  });

  test('release builds need wss', () {
    expect(AppConfig.checkWsScheme(Uri.parse('wss://x/ws/calls/'), isRelease: true), isNull);
    expect(AppConfig.checkWsScheme(Uri.parse('ws://x/ws/calls/'), isRelease: false), isNull);
    expect(AppConfig.checkWsScheme(Uri.parse('ws://x/ws/calls/'), isRelease: true), contains('wss://'));
  });
}
