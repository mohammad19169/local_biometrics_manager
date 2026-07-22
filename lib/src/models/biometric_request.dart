import 'biometric_type.dart';

/// Optional look-and-feel customisation for the authentication prompt.
///
/// Colors and the custom icon are **Android only** — iOS renders the system
/// Face ID / Touch ID sheet and does not allow this level of theming. The
/// fields are ignored on iOS rather than throwing, so the same [BiometricRequest]
/// works unchanged on both platforms.
class BiometricUIConfig {
  /// Accent color for buttons on Android, encoded as a 32-bit ARGB integer
  /// (e.g. `0xFF6200EE`). Use `Color.value` from `dart:ui` to obtain one.
  final int? primaryColorArgb;

  /// Background color of the prompt sheet on Android (ARGB int).
  final int? backgroundColorArgb;

  /// Text for the negative / cancel button on Android. Defaults to a localized
  /// "Cancel" if omitted.
  final String? negativeButtonText;

  /// Name of a drawable resource on Android to show as the prompt icon.
  /// Must exist under `android/app/src/main/res/drawable`.
  final String? androidIconResource;

  const BiometricUIConfig({
    this.primaryColorArgb,
    this.backgroundColorArgb,
    this.negativeButtonText,
    this.androidIconResource,
  });

  Map<String, dynamic> toMap() => <String, dynamic>{
        'primaryColorArgb': primaryColorArgb,
        'backgroundColorArgb': backgroundColorArgb,
        'negativeButtonText': negativeButtonText,
        'androidIconResource': androidIconResource,
      };
}

/// Everything needed to start a single authentication attempt.
///
/// The only required field is [title]; sensible defaults cover the rest so the
/// simplest call is `BiometricRequest(title: 'Sign in')`.
class BiometricRequest {
  /// Prompt title. Required on both platforms.
  final String title;

  /// Optional secondary line under the title (Android).
  final String? subtitle;

  /// Optional longer description shown in the prompt body.
  final String? description;

  /// Advisory list of acceptable authentication types. An empty list (the
  /// default) means "any available biometric".
  ///
  /// Important platform limitation: neither Android's `BiometricPrompt` nor
  /// iOS's `LocalAuthentication` lets an app force a *single* biometric
  /// modality (e.g. "face only" or "fingerprint only"). The OS always offers
  /// whatever the user has enrolled, so listing specific biometrics here is a
  /// hint, not a hard filter — do not rely on it to exclude a modality.
  ///
  /// The one part that is actually honored: including
  /// [BiometricType.deviceCredentials] (or [BiometricType.any]) permits the
  /// device PIN / pattern / passcode, exactly like [allowDeviceFallback].
  final List<BiometricType> allowedTypes;

  /// Allow the device PIN / pattern / password as a fallback when biometrics
  /// fail or are unavailable. When `true` the OS may show a "Use PIN" button.
  final bool allowDeviceFallback;

  /// Require an explicit confirmation tap after a passive match (e.g. face).
  /// Maps to `BiometricPrompt.Builder.setConfirmationRequired` on Android.
  final bool requireConfirmation;

  /// Optional Android-only theming. Ignored on iOS.
  final BiometricUIConfig? uiConfig;

  /// How long to wait before the attempt auto-fails with a timeout error.
  /// The native layer arms a timer and calls [cancelAuthentication] internally.
  final int timeoutSeconds;

  /// Whether to show an explicit cancel button. Most platforms show one by
  /// default; set to `false` to hide it where supported.
  final bool showCancelButton;

  const BiometricRequest({
    required this.title,
    this.subtitle,
    this.description,
    this.allowedTypes = const <BiometricType>[],
    this.allowDeviceFallback = false,
    this.requireConfirmation = true,
    this.uiConfig,
    this.timeoutSeconds = 30,
    this.showCancelButton = true,
  });

  Map<String, dynamic> toMap() => <String, dynamic>{
        'title': title,
        'subtitle': subtitle,
        'description': description,
        'allowedTypes': allowedTypes.map((t) => t.wireName).toList(),
        'allowDeviceFallback': allowDeviceFallback,
        'requireConfirmation': requireConfirmation,
        'uiConfig': uiConfig?.toMap(),
        'timeoutSeconds': timeoutSeconds,
        'showCancelButton': showCancelButton,
      };
}
