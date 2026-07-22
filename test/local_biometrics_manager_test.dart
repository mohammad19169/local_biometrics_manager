import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:local_biometrics_manager/local_biometrics_manager.dart';
import 'package:local_biometrics_manager/src/local_biometrics_manager_method_channel.dart';
import 'package:local_biometrics_manager/src/local_biometrics_manager_platform.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';

/// A hand-written fake platform so we can drive the facade without any native
/// code. Because [LocalBiometricsManagerPlatform] uses a verification token, we
/// mix in [MockPlatformInterfaceMixin] to satisfy the token check in tests.
class _FakePlatform
    with MockPlatformInterfaceMixin
    implements LocalBiometricsManagerPlatform {
  BiometricRequest? lastRequest;
  bool cancelCalled = false;
  final _controller = StreamController<BiometricStatus>.broadcast();

  @override
  Future<BiometricStatus> getBiometricStatus() async => const BiometricStatus(
        isAvailable: true,
        availableTypes: [BiometricType.fingerprint, BiometricType.face],
        isEnrolled: true,
      );

  @override
  Future<AuthenticationResult> authenticate(BiometricRequest request) async {
    lastRequest = request;
    return AuthenticationResult.success(BiometricType.fingerprint);
  }

  @override
  Future<bool> isBiometricSupported(BiometricType type) async =>
      type == BiometricType.fingerprint;

  @override
  Future<void> cancelAuthentication() async {
    cancelCalled = true;
  }

  @override
  Stream<BiometricStatus> get onBiometricStatusChanged => _controller.stream;

  void pushStatus(BiometricStatus status) => _controller.add(status);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('LocalBiometricsManager facade', () {
    late _FakePlatform fake;

    setUp(() {
      fake = _FakePlatform();
      LocalBiometricsManagerPlatform.instance = fake;
    });

    test('getBiometricStatus forwards to the platform', () async {
      final status = await LocalBiometricsManager.instance.getBiometricStatus();
      expect(status.isAvailable, isTrue);
      expect(status.availableTypes, contains(BiometricType.face));
    });

    test('authenticate passes the request through and returns success',
        () async {
      final result = await LocalBiometricsManager.instance.authenticate(
        const BiometricRequest(title: 'Test'),
      );
      expect(result.isSuccess, isTrue);
      expect(result.usedType, BiometricType.fingerprint);
      expect(fake.lastRequest?.title, 'Test');
    });

    test('isBiometricSupported returns per-type answers', () async {
      expect(
        await LocalBiometricsManager.instance
            .isBiometricSupported(BiometricType.fingerprint),
        isTrue,
      );
      expect(
        await LocalBiometricsManager.instance
            .isBiometricSupported(BiometricType.iris),
        isFalse,
      );
    });

    test('cancelAuthentication reaches the platform', () async {
      await LocalBiometricsManager.instance.cancelAuthentication();
      expect(fake.cancelCalled, isTrue);
    });

    test('onBiometricStatusChanged surfaces streamed updates', () async {
      final future = LocalBiometricsManager.instance.onBiometricStatusChanged
          .first;
      fake.pushStatus(BiometricStatus.unavailable);
      final received = await future;
      expect(received.isAvailable, isFalse);
    });
  });

  group('Model decoding', () {
    test('BiometricStatus.fromMap parses nested objects', () {
      final status = BiometricStatus.fromMap({
        'isAvailable': true,
        'availableTypes': ['fingerprint', 'face', 'multi'],
        'isEnrolled': true,
        'lockoutStatus': {
          'isLockedOut': true,
          'isPermanentLockout': false,
          'remainingSeconds': 30,
        },
        'hardwareInfo': {
          'hasFingerprintSensor': true,
          'canAuthenticateStrong': true,
          'canAuthenticateWeak': true,
          'deviceModel': 'Pixel 7',
          'androidSdkInt': 33,
        },
      });

      expect(status.availableTypes.length, 3);
      expect(status.availableTypes, contains(BiometricType.multi));
      expect(status.lockoutStatus?.isLockedOut, isTrue);
      expect(status.lockoutStatus?.remainingSeconds, 30);
      expect(status.hardwareInfo?.deviceModel, 'Pixel 7');
      expect(status.hardwareInfo?.androidSdkInt, 33);
      expect(status.hardwareInfo?.canAuthenticateStrong, isTrue);
      expect(status.hardwareInfo?.canAuthenticateWeak, isTrue);
    });

    test('hardware info defaults the enrolment signals to false', () {
      // A device that reports only a sensor flag should not imply it can
      // authenticate — the can* fields must default to false.
      final info = BiometricHardwareInfo.fromMap({'hasFingerprintSensor': true});
      expect(info.hasFingerprintSensor, isTrue);
      expect(info.canAuthenticateStrong, isFalse);
      expect(info.canAuthenticateWeak, isFalse);
    });

    test('AuthenticationResult.fromMap handles success and failure', () {
      final ok = AuthenticationResult.fromMap({
        'isSuccess': true,
        'usedType': 'face',
        'timestampMillis': 1700000000000,
      });
      expect(ok.isSuccess, isTrue);
      expect(ok.usedType, BiometricType.face);
      expect(ok.timestamp.millisecondsSinceEpoch, 1700000000000);

      final fail = AuthenticationResult.fromMap({
        'isSuccess': false,
        'errorCode': BiometricErrorCode.lockout,
        'errorMessage': 'locked',
      });
      expect(fail.isSuccess, isFalse);
      expect(fail.errorCode, BiometricErrorCode.lockout);
    });

    test('unknown biometric wire name falls back to any', () {
      expect(
        BiometricTypeCodec.fromWireName('hologram'),
        BiometricType.any,
      );
    });

    test('BiometricRequest.toMap serialises all fields', () {
      final map = const BiometricRequest(
        title: 'Login',
        subtitle: 'sub',
        allowedTypes: [BiometricType.fingerprint],
        allowDeviceFallback: true,
        timeoutSeconds: 15,
      ).toMap();

      expect(map['title'], 'Login');
      expect(map['allowedTypes'], ['fingerprint']);
      expect(map['allowDeviceFallback'], isTrue);
      expect(map['timeoutSeconds'], 15);
    });

    test('deviceCredentials in allowedTypes serialises for the native side', () {
      // The native layers read this wire name to permit PIN/passcode even when
      // allowDeviceFallback is false, so the exact string matters.
      final map = const BiometricRequest(
        title: 'Login',
        allowedTypes: [BiometricType.face, BiometricType.deviceCredentials],
      ).toMap();
      expect(map['allowedTypes'], ['face', 'deviceCredentials']);
    });
  });

  group('MethodChannel implementation', () {
    const channel = MethodChannel('local_biometrics_manager/methods');
    final impl = MethodChannelLocalBiometricsManager();
    final log = <MethodCall>[];

    setUp(() {
      log.clear();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        log.add(call);
        switch (call.method) {
          case 'getBiometricStatus':
            return {
              'isAvailable': true,
              'availableTypes': ['fingerprint'],
              'isEnrolled': true,
            };
          case 'authenticate':
            return {
              'isSuccess': true,
              'usedType': 'fingerprint',
              'timestampMillis': 1700000000000,
            };
          case 'isBiometricSupported':
            return true;
          case 'cancelAuthentication':
            return null;
        }
        return null;
      });
    });

    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    });

    test('getBiometricStatus decodes the platform map', () async {
      final status = await impl.getBiometricStatus();
      expect(status.isAvailable, isTrue);
      expect(log.single.method, 'getBiometricStatus');
    });

    test('authenticate sends the serialised request', () async {
      final result =
          await impl.authenticate(const BiometricRequest(title: 'Hi'));
      expect(result.isSuccess, isTrue);
      final args = log.single.arguments as Map;
      expect(args['title'], 'Hi');
    });

    test('authenticate converts a PlatformException into a failure result',
        () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        throw PlatformException(
          code: BiometricErrorCode.canceled,
          message: 'User cancelled',
        );
      });

      final result =
          await impl.authenticate(const BiometricRequest(title: 'Hi'));
      expect(result.isSuccess, isFalse);
      expect(result.errorCode, BiometricErrorCode.canceled);
      expect(result.errorMessage, 'User cancelled');
    });
  });
}
