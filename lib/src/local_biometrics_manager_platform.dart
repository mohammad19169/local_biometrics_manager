import 'package:plugin_platform_interface/plugin_platform_interface.dart';

import 'models/authentication_result.dart';
import 'models/biometric_request.dart';
import 'models/biometric_status.dart';
import 'models/biometric_type.dart';
import 'local_biometrics_manager_method_channel.dart';

/// The interface every platform implementation must satisfy.
///
/// We use [PlatformInterface] (from `plugin_platform_interface`) rather than a
/// plain abstract class so that third-party implementations are forced to
/// `extends` this class and register through [instance]. That token check stops
/// someone accidentally `implements`-ing the interface and silently breaking
/// when we add new methods.
abstract class LocalBiometricsManagerPlatform extends PlatformInterface {
  LocalBiometricsManagerPlatform() : super(token: _token);

  static final Object _token = Object();

  static LocalBiometricsManagerPlatform _instance =
      MethodChannelLocalBiometricsManager();

  /// The active platform implementation. Defaults to the method-channel one.
  static LocalBiometricsManagerPlatform get instance => _instance;

  /// Allows tests (and alternative platform packages) to swap the backend.
  static set instance(LocalBiometricsManagerPlatform value) {
    PlatformInterface.verifyToken(value, _token);
    _instance = value;
  }

  Future<BiometricStatus> getBiometricStatus() {
    throw UnimplementedError('getBiometricStatus() has not been implemented.');
  }

  Future<AuthenticationResult> authenticate(BiometricRequest request) {
    throw UnimplementedError('authenticate() has not been implemented.');
  }

  Future<bool> isBiometricSupported(BiometricType type) {
    throw UnimplementedError('isBiometricSupported() has not been implemented.');
  }

  Future<void> cancelAuthentication() {
    throw UnimplementedError('cancelAuthentication() has not been implemented.');
  }

  /// Broadcast stream of status changes (enrolment, lockout, availability).
  Stream<BiometricStatus> get onBiometricStatusChanged {
    throw UnimplementedError(
        'onBiometricStatusChanged has not been implemented.');
  }
}
