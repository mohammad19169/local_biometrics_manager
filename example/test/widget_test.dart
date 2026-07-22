// Smoke test for the example app.
//
// The example talks to a native plugin, so we mock the method channel and just
// verify the UI builds and renders the top-level widgets.

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:local_biometrics_manager_example/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const methods = MethodChannel('local_biometrics_manager/methods');

  setUp(() {
    // Answer the status query so the app can build without a real device.
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(methods, (call) async {
      if (call.method == 'getBiometricStatus') {
        return {
          'isAvailable': true,
          'availableTypes': ['fingerprint'],
          'isEnrolled': true,
        };
      }
      return null;
    });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(methods, null);
  });

  testWidgets('example app renders the home screen', (tester) async {
    await tester.pumpWidget(const ExampleApp());
    await tester.pump();

    expect(find.text('local_biometrics_manager'), findsOneWidget);
    expect(find.text('Authenticate'), findsOneWidget);
  });
}
