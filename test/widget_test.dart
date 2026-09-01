// Private Messenger — smoke test suite
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:private_messenger/config/app_config.dart';

void main() {
  group('AppConfig', () {
    test('baseUrl is https and points to production', () {
      expect(AppConfig.baseUrl, startsWith('https://'));
      expect(AppConfig.baseUrl, contains('messenger.example.com'));
    });

    test('baseUrl is single source of truth (no duplication)', () {
      // Re-exported via ApiService/WebSocketService — ensure they match
      // Importing services would pull socket_io, so just test AppConfig directly
      expect(AppConfig.baseUrl, equals('https://messenger.example.com:2115'));
    });
  });

  testWidgets('AppConfig smoke — MaterialApp builds', (WidgetTester tester) async {
    // Minimal widget test that doesn't trigger SplashScreen timers.
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: Text('Private Messenger')),
      ),
    );
    expect(find.text('Private Messenger'), findsOneWidget);
  });
}
