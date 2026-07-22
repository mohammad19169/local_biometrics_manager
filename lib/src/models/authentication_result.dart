import 'biometric_type.dart';

/// The canonical error codes the plugin can report. Keeping them in one place
/// means Dart callers and both native layers agree on the exact strings.
class BiometricErrorCode {
  const BiometricErrorCode._();

  /// Biometric hardware not available on this device.
  static const String unavailable = 'BIOMETRIC_UNAVAILABLE';

  /// Hardware exists but the user has not enrolled any biometric.
  static const String notEnrolled = 'BIOMETRIC_NOT_ENROLLED';

  /// Too many failed attempts; sensor is locked out.
  static const String lockout = 'BIOMETRIC_LOCKOUT';

  /// The user cancelled (tapped cancel, pressed back, etc.).
  static const String canceled = 'BIOMETRIC_CANCELED';

  /// The request exceeded its configured timeout.
  static const String timeout = 'BIOMETRIC_TIMEOUT';

  /// A general failure that doesn't fit the more specific codes.
  static const String failed = 'BIOMETRIC_FAILED';
}

/// The outcome of a single [LocalBiometricsManager.authenticate] call.
class AuthenticationResult {
  /// `true` only when the user successfully authenticated.
  final bool isSuccess;

  /// Which type actually satisfied the request, when known.
  final BiometricType? usedType;

  /// Human-readable message describing a failure (null on success).
  final String? errorMessage;

  /// One of [BiometricErrorCode] on failure (null on success).
  final String? errorCode;

  /// When the result was produced. Defaults to "now" if the native side did
  /// not attach a timestamp.
  final DateTime timestamp;

  AuthenticationResult({
    required this.isSuccess,
    this.usedType,
    this.errorMessage,
    this.errorCode,
    DateTime? timestamp,
  }) : timestamp = timestamp ?? DateTime.now();

  /// Build a successful result for [type].
  factory AuthenticationResult.success(BiometricType type) {
    return AuthenticationResult(isSuccess: true, usedType: type);
  }

  /// Build a failure result with a [code] and optional [message].
  factory AuthenticationResult.failure(String code, [String? message]) {
    return AuthenticationResult(
      isSuccess: false,
      errorCode: code,
      errorMessage: message,
    );
  }

  factory AuthenticationResult.fromMap(Map<dynamic, dynamic> map) {
    final millis = map['timestampMillis'] as int?;
    return AuthenticationResult(
      isSuccess: map['isSuccess'] as bool? ?? false,
      usedType: map['usedType'] == null
          ? null
          : BiometricTypeCodec.fromWireName(map['usedType'] as String?),
      errorMessage: map['errorMessage'] as String?,
      errorCode: map['errorCode'] as String?,
      timestamp: millis != null
          ? DateTime.fromMillisecondsSinceEpoch(millis)
          : null,
    );
  }

  @override
  String toString() => isSuccess
      ? 'AuthenticationResult(success, type: $usedType)'
      : 'AuthenticationResult(failure, code: $errorCode, msg: $errorMessage)';
}
