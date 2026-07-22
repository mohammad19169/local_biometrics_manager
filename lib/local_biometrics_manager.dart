/// Advanced biometric authentication for Flutter.
///
/// See [LocalBiometricsManager] for the main entry point.
library local_biometrics_manager;

import 'src/local_biometrics_manager_platform.dart';
import 'src/models/authentication_result.dart';
import 'src/models/biometric_request.dart';
import 'src/models/biometric_status.dart';
import 'src/models/biometric_type.dart';

// Re-export the public model types so consumers only need a single import.
export 'src/models/authentication_result.dart';
export 'src/models/biometric_request.dart';
export 'src/models/biometric_status.dart';
export 'src/models/biometric_type.dart';

/// The public facade of the plugin.
///
/// Grab the singleton with [instance] and call the async methods:
///
/// ```dart
/// final manager = LocalBiometricsManager.instance;
/// final status = await manager.getBiometricStatus();
/// if (status.isAvailable && status.isEnrolled) {
///   final result = await manager.authenticate(
///     const BiometricRequest(title: 'Please verify it is you'),
///   );
///   if (result.isSuccess) { /* unlock */ }
/// }
/// ```
///
/// This class is intentionally thin — it just forwards to the active
/// [LocalBiometricsManagerPlatform]. That keeps the surface easy to mock in
/// tests (swap the platform instance) and free of platform imports.
class LocalBiometricsManager {
  LocalBiometricsManager._();

  static final LocalBiometricsManager _instance = LocalBiometricsManager._();

  /// The shared singleton instance.
  static LocalBiometricsManager get instance => _instance;

  LocalBiometricsManagerPlatform get _platform =>
      LocalBiometricsManagerPlatform.instance;

  /// Query the current biometric status (availability, enrolment, lockout).
  Future<BiometricStatus> getBiometricStatus() =>
      _platform.getBiometricStatus();

  /// Prompt the user to authenticate.
  ///
  /// Always resolves to an [AuthenticationResult] — routine outcomes such as
  /// the user cancelling are reported via [AuthenticationResult.errorCode]
  /// rather than by throwing.
  Future<AuthenticationResult> authenticate(BiometricRequest request) =>
      _platform.authenticate(request);

  /// Whether the *hardware* for a specific [BiometricType] exists on the
  /// device.
  ///
  /// This is a capability check, not an enrolment check — it can return `true`
  /// for a type the user has not enrolled. Use [getBiometricStatus] (its
  /// `isEnrolled` / `isAvailable`) to know whether a prompt would succeed.
  Future<bool> isBiometricSupported(BiometricType type) =>
      _platform.isBiometricSupported(type);

  /// Cancel an in-flight [authenticate] call, dismissing the prompt.
  Future<void> cancelAuthentication() => _platform.cancelAuthentication();

  /// A broadcast stream that emits whenever the biometric status changes —
  /// for example when the user enrols a new fingerprint or the sensor locks
  /// out. Listen to keep your UI in sync without polling.
  Stream<BiometricStatus> get onBiometricStatusChanged =>
      _platform.onBiometricStatusChanged;
}
