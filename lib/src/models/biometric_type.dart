/// The kinds of biometric (and non-biometric fallback) authentication this
/// plugin can work with.
///
/// Not every value maps 1:1 to a real sensor on every platform. For example
/// iOS exposes Face ID / Touch ID only, so [iris] and [voice] will simply never
/// appear in the list of available types on iOS. Treat this enum as the union
/// of everything the plugin *understands*, not everything a given device has.
enum BiometricType {
  /// Fingerprint sensor (Touch ID on iOS, fingerprint on Android).
  fingerprint,

  /// Face recognition (Face ID on iOS, face unlock on Android).
  face,

  /// Iris scanning (available on a small number of Android devices).
  iris,

  /// Voice recognition. Rare, exposed here for completeness.
  voice,

  /// The device PIN / pattern / password used as a fallback.
  deviceCredentials,

  /// "Any available biometric" — let the OS pick the strongest option.
  any,

  /// More than one biometric type is enrolled and can be used.
  multi,
}

/// Helpers to convert [BiometricType] to/from the string values that travel
/// across the platform channel. Keeping the wire format as plain strings makes
/// the native side (Kotlin / Swift) easy to read and debug.
extension BiometricTypeCodec on BiometricType {
  /// The stable wire name for this type.
  String get wireName => name;

  /// Parse a wire name coming back from the native side. Unknown values fall
  /// back to [BiometricType.any] so a newer native layer can't crash old Dart.
  static BiometricType fromWireName(String? value) {
    if (value == null) return BiometricType.any;
    return BiometricType.values.firstWhere(
      (t) => t.name == value,
      orElse: () => BiometricType.any,
    );
  }

  /// Convenience for decoding a list of wire names.
  static List<BiometricType> listFromWire(List<dynamic>? raw) {
    if (raw == null) return const <BiometricType>[];
    return raw
        .map((e) => BiometricTypeCodec.fromWireName(e as String?))
        .toList(growable: false);
  }
}
