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
///
/// The `has*Sensor` flags report *hardware presence only* — they are `true`
/// even when the user has not enrolled that biometric. For "can I authenticate
/// right now", use [canAuthenticateStrong] / [canAuthenticateWeak] (or the
/// higher-level [BiometricStatus.isEnrolled]).
class BiometricHardwareInfo {
  /// `true` if fingerprint sensor hardware is present, regardless of enrolment.
  final bool hasFingerprintSensor;

  /// `true` if face-recognition hardware is exposed to apps.
  ///
  /// Note: many Android phones have a lock-screen "Face Unlock" that is **not**
  /// exposed to third-party apps. On those devices this is `false` even though
  /// the phone can unlock with a face.
  final bool hasFaceSensor;

  /// `true` if iris hardware is present (a few Android devices; never on iOS).
  final bool hasIrisSensor;

  /// `true` if a Class 3 (strong) biometric can authenticate right now. Unlike
  /// the `has*Sensor` flags, this is enrolment-aware.
  final bool canAuthenticateStrong;

  /// `true` if a Class 2 (weak) biometric — some face unlocks, for example —
  /// can authenticate right now. Enrolment-aware.
  final bool canAuthenticateWeak;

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
    this.canAuthenticateStrong = false,
    this.canAuthenticateWeak = false,
    this.deviceModel,
    this.osVersion,
    this.androidSdkInt,
  });

  factory BiometricHardwareInfo.fromMap(Map<dynamic, dynamic> map) {
    return BiometricHardwareInfo(
      hasFingerprintSensor: map['hasFingerprintSensor'] as bool? ?? false,
      hasFaceSensor: map['hasFaceSensor'] as bool? ?? false,
      hasIrisSensor: map['hasIrisSensor'] as bool? ?? false,
      canAuthenticateStrong: map['canAuthenticateStrong'] as bool? ?? false,
      canAuthenticateWeak: map['canAuthenticateWeak'] as bool? ?? false,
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
  /// `true` when at least one biometric is enrolled and usable right now. This
  /// is the field to gate your "Authenticate" button on.
  final bool isAvailable;

  /// Biometric modalities whose *hardware* is present on the device.
  ///
  /// This reflects sensors, NOT enrolment: a type can appear here even when the
  /// user has not enrolled it (e.g. `fingerprint` on a device with a sensor but
  /// no saved fingerprints). Reported consistently on Android and iOS. Use
  /// [isEnrolled] / [isAvailable] to decide whether a prompt would succeed.
  final List<BiometricType> availableTypes;

  /// `true` when the user has enrolled at least one biometric, so a prompt
  /// would succeed. Derived from the OS `canAuthenticate` check, not from
  /// hardware flags. Note: Android cannot report *which* modality is enrolled.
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
