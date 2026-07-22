import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'models/authentication_result.dart';
import 'models/biometric_request.dart';
import 'models/biometric_status.dart';
import 'models/biometric_type.dart';
import 'local_biometrics_manager_platform.dart';

/// The default implementation that talks to the native side over a
/// [MethodChannel] (for request/response) and an [EventChannel] (for the
/// status stream).
class MethodChannelLocalBiometricsManager
    extends LocalBiometricsManagerPlatform {
  /// Method channel used for one-shot calls.
  @visibleForTesting
  final MethodChannel methodChannel =
      const MethodChannel('local_biometrics_manager/methods');

  /// Event channel used for the continuous status stream.
  @visibleForTesting
  final EventChannel eventChannel =
      const EventChannel('local_biometrics_manager/status');

  // Lazily created so we only open the native stream once, and share it among
  // all listeners via a broadcast stream.
  Stream<BiometricStatus>? _statusStream;

  @override
  Future<BiometricStatus> getBiometricStatus() async {
    final result = await methodChannel
        .invokeMethod<Map<dynamic, dynamic>>('getBiometricStatus');
    if (result == null) return BiometricStatus.unavailable;
    return BiometricStatus.fromMap(result);
  }

  @override
  Future<AuthenticationResult> authenticate(BiometricRequest request) async {
    try {
      final result = await methodChannel.invokeMethod<Map<dynamic, dynamic>>(
        'authenticate',
        request.toMap(),
      );
      if (result == null) {
        return AuthenticationResult.failure(
          BiometricErrorCode.failed,
          'No result returned from the platform.',
        );
      }
      return AuthenticationResult.fromMap(result);
    } on PlatformException catch (e) {
      // The native side signals typed failures by throwing a PlatformException
      // whose `code` is already one of our BiometricErrorCode values. We turn
      // that back into a normal result object so callers never have to
      // try/catch around a routine "user cancelled" outcome.
      return AuthenticationResult.failure(
        e.code,
        e.message ?? 'Authentication failed.',
      );
    }
  }

  @override
  Future<bool> isBiometricSupported(BiometricType type) async {
    final supported = await methodChannel.invokeMethod<bool>(
      'isBiometricSupported',
      <String, dynamic>{'type': type.wireName},
    );
    return supported ?? false;
  }

  @override
  Future<void> cancelAuthentication() async {
    await methodChannel.invokeMethod<void>('cancelAuthentication');
  }

  @override
  Stream<BiometricStatus> get onBiometricStatusChanged {
    _statusStream ??= eventChannel
        .receiveBroadcastStream()
        .map((event) => BiometricStatus.fromMap(event as Map<dynamic, dynamic>))
        .asBroadcastStream();
    return _statusStream!;
  }
}
