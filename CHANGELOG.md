# Changelog

## 0.1.3

- Point `homepage` at https://solaxsoftwares.com to match the verified
  publisher. No functional changes.

## 0.1.2

- Fix: `BiometricRequest.allowedTypes` was accepted but ignored by the native
  layers. Including `deviceCredentials` (or `any`) now permits the device
  PIN/pattern/passcode on both platforms. Documented clearly that the OS does
  not allow forcing a single biometric modality (face-only / fingerprint-only).
- Fix: `BiometricStatus.availableTypes` now means "hardware present" on **both**
  Android and iOS (iOS previously gated it on enrolment), so the field is
  consistent cross-platform. Use `isEnrolled` / `isAvailable` for usability.
- Add enrolment-aware `canAuthenticateStrong` / `canAuthenticateWeak` to
  `BiometricHardwareInfo`.
- Docs: clarified that `has*Sensor` and `isBiometricSupported` report hardware
  capability, not enrolment.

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
