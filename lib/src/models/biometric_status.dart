import 'biometric_type.dart';

/// Describes whether the sensor is temporarily or permanently locked because of
/// too many failed attempts.
class BiometricLockoutStatus {
  /// `true` if authentication is currently blocked.
  final bool isLockedOut;

  /// `true` when the lockout can only be cleared with device credentials
  /// (a "permanent" lockout, as opposed to a short cooldown).
  final bool isPermanentLockout;

  /// Best-effort estimate of seconds until a temporary lockout clears.
  /// `null` when unknown or not applicable.
  final int? remainingSeconds;

  const BiometricLockoutStatus({
    required this.isLockedOut,
    required this.isPermanentLockout,
    this.remainingSeconds,
  });

  factory BiometricLockoutStatus.fromMap(Map<dynamic, dynamic> map) {
    return BiometricLockoutStatus(
      isLockedOut: map['isLockedOut'] as bool? ?? false,
      isPermanentLockout: map['isPermanentLockout'] as bool? ?? false,
      remainingSeconds: map['remainingSeconds'] as int?,
    );
  }

  /// A convenient "everything is fine" value.
  static const BiometricLockoutStatus none = BiometricLockoutStatus(
    isLockedOut: false,
    isPermanentLockout: false,
  );
}

/// Static hardware / OS details, handy for logging and for adapting the UI.
class BiometricHardwareInfo {
  final bool hasFingerprintSensor;
  final bool hasFaceSensor;
  final bool hasIrisSensor;

  /// Human readable device model, e.g. `Pixel 7` or `iPhone15,2`.
  final String? deviceModel;

  /// OS version string, e.g. `13` (Android) or `17.1` (iOS).
  final String? osVersion;

  /// Android API level when on Android, otherwise `null`.
  final int? androidSdkInt;

  const BiometricHardwareInfo({
    this.hasFingerprintSensor = false,
    this.hasFaceSensor = false,
    this.hasIrisSensor = false,
    this.deviceModel,
    this.osVersion,
    this.androidSdkInt,
  });

  factory BiometricHardwareInfo.fromMap(Map<dynamic, dynamic> map) {
    return BiometricHardwareInfo(
      hasFingerprintSensor: map['hasFingerprintSensor'] as bool? ?? false,
      hasFaceSensor: map['hasFaceSensor'] as bool? ?? false,
      hasIrisSensor: map['hasIrisSensor'] as bool? ?? false,
      deviceModel: map['deviceModel'] as String?,
      osVersion: map['osVersion'] as String?,
      androidSdkInt: map['androidSdkInt'] as int?,
    );
  }
}

/// A snapshot of the device's current biometric capability.
///
/// This is what [LocalBiometricsManager.getBiometricStatus] returns and what
/// flows through [LocalBiometricsManager.onBiometricStatusChanged].
class BiometricStatus {
  /// `true` when at least one biometric can be used right now.
  final bool isAvailable;

  /// The biometric types the device supports (hardware present).
  final List<BiometricType> availableTypes;

  /// `true` when the user has actually enrolled at least one biometric.
  final bool isEnrolled;

  /// Current lockout state, or `null` if not reported.
  final BiometricLockoutStatus? lockoutStatus;

  /// Hardware / OS details, or `null` if not reported.
  final BiometricHardwareInfo? hardwareInfo;

  const BiometricStatus({
    required this.isAvailable,
    required this.availableTypes,
    required this.isEnrolled,
    this.lockoutStatus,
    this.hardwareInfo,
  });

  factory BiometricStatus.fromMap(Map<dynamic, dynamic> map) {
    return BiometricStatus(
      isAvailable: map['isAvailable'] as bool? ?? false,
      availableTypes:
          BiometricTypeCodec.listFromWire(map['availableTypes'] as List?),
      isEnrolled: map['isEnrolled'] as bool? ?? false,
      lockoutStatus: map['lockoutStatus'] is Map
          ? BiometricLockoutStatus.fromMap(
              map['lockoutStatus'] as Map<dynamic, dynamic>)
          : null,
      hardwareInfo: map['hardwareInfo'] is Map
          ? BiometricHardwareInfo.fromMap(
              map['hardwareInfo'] as Map<dynamic, dynamic>)
          : null,
    );
  }

  /// A safe "nothing available" default, useful before the first real query.
  static const BiometricStatus unavailable = BiometricStatus(
    isAvailable: false,
    availableTypes: <BiometricType>[],
    isEnrolled: false,
  );
}
