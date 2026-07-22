# Changelog

## 0.1.1

- Add Swift Package Manager support for iOS (alongside CocoaPods).
- Shorten the package description to meet pub.dev length guidelines.
- Rename the Android/Kotlin namespace to `com.solax.umer`.

## 0.1.0

Initial release.

- Biometric status queries: availability, enrolment, available types, lockout
  and hardware info.
- Authentication with a customizable prompt (title, subtitle, description),
  optional device-credential fallback, confirmation requirement and a
  configurable timeout.
- Android-only prompt theming via `BiometricUIConfig`.
- `isBiometricSupported` per-type capability check.
- `cancelAuthentication` to dismiss an in-flight prompt.
- Live `onBiometricStatusChanged` stream.
- Android implementation on AndroidX `BiometricPrompt` (API 21+).
- iOS implementation on `LocalAuthentication` (iOS 12+).
- Unit tests covering the facade, model decoding and the method channel.
