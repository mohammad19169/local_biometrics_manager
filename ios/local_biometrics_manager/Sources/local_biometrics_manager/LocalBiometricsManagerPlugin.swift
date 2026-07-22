import Flutter
import UIKit
import LocalAuthentication

/// iOS implementation of the local_biometrics_manager plugin.
///
/// Uses Apple's `LocalAuthentication` framework. On iOS the OS renders the
/// Face ID / Touch ID sheet itself, so the Android-only theming fields in the
/// Dart `BiometricUIConfig` are accepted but ignored here.
public class LocalBiometricsManagerPlugin: NSObject, FlutterPlugin, FlutterStreamHandler {

    private var statusSink: FlutterEventSink?

    /// The context for the current authentication attempt. Kept so
    /// `cancelAuthentication` can invalidate it. A fresh `LAContext` is created
    /// for every attempt — reusing one after a result is not supported by Apple.
    private var activeContext: LAContext?

    // MARK: - Registration

    public static func register(with registrar: FlutterPluginRegistrar) {
        let methodChannel = FlutterMethodChannel(
            name: "local_biometrics_manager/methods",
            binaryMessenger: registrar.messenger()
        )
        let eventChannel = FlutterEventChannel(
            name: "local_biometrics_manager/status",
            binaryMessenger: registrar.messenger()
        )

        let instance = LocalBiometricsManagerPlugin()
        registrar.addMethodCallDelegate(instance, channel: methodChannel)
        eventChannel.setStreamHandler(instance)
    }

    // MARK: - Method channel

    public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
        switch call.method {
        case "getBiometricStatus":
            result(buildStatusMap())
        case "isBiometricSupported":
            let type = (call.arguments as? [String: Any])?["type"] as? String ?? "any"
            result(isTypeSupported(type))
        case "cancelAuthentication":
            activeContext?.invalidate()
            activeContext = nil
            result(nil)
        case "authenticate":
            handleAuthenticate(call, result: result)
        default:
            result(FlutterMethodNotImplemented)
        }
    }

    // MARK: - Status / capability

    /// Builds the status dictionary that maps onto Dart's `BiometricStatus`.
    private func buildStatusMap() -> [String: Any?] {
        let context = LAContext()
        var error: NSError?
        let canEvaluate = context.canEvaluatePolicy(
            .deviceOwnerAuthenticationWithBiometrics, error: &error
        )

        // Report hardware presence regardless of enrolment, to stay consistent
        // with Android's `availableTypes`. `biometryType` is populated by the
        // canEvaluatePolicy call above even when the failure is "not enrolled".
        var availableTypes: [String] = []
        switch context.biometryType {
        case .faceID: availableTypes.append("face")
        case .touchID: availableTypes.append("fingerprint")
        default: break
        }

        // A non-nil error with code `biometryLockout` means too many attempts.
        let isLockout = (error?.code == LAError.biometryLockout.rawValue)
        // `biometryNotEnrolled` distinguishes "no fingerprints saved" from
        // "no sensor at all".
        let notEnrolled = (error?.code == LAError.biometryNotEnrolled.rawValue)

        return [
            "isAvailable": canEvaluate,
            "availableTypes": availableTypes,
            "isEnrolled": canEvaluate && !notEnrolled,
            "lockoutStatus": [
                "isLockedOut": isLockout,
                "isPermanentLockout": isLockout,
                "remainingSeconds": nil
            ] as [String: Any?],
            "hardwareInfo": buildHardwareInfo(context)
        ]
    }

    private func buildHardwareInfo(_ context: LAContext) -> [String: Any?] {
        // Touch the policy so `biometryType` is populated.
        _ = context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil)
        let type = context.biometryType
        let canBiometric = context.canEvaluatePolicy(
            .deviceOwnerAuthenticationWithBiometrics, error: nil
        )
        return [
            "hasFingerprintSensor": type == .touchID,
            "hasFaceSensor": type == .faceID,
            "hasIrisSensor": false, // iOS has no iris hardware
            // iOS biometrics are always Class 3 (strong), so weak == strong.
            "canAuthenticateStrong": canBiometric,
            "canAuthenticateWeak": canBiometric,
            "deviceModel": UIDevice.current.model,
            "osVersion": UIDevice.current.systemVersion,
            "androidSdkInt": nil
        ]
    }

    private func isTypeSupported(_ type: String) -> Bool {
        let context = LAContext()
        var error: NSError?
        let canBiometric = context.canEvaluatePolicy(
            .deviceOwnerAuthenticationWithBiometrics, error: &error
        )
        switch type {
        case "fingerprint":
            return canBiometric && context.biometryType == .touchID
        case "face":
            return canBiometric && context.biometryType == .faceID
        case "deviceCredentials":
            // Passcode fallback is available whenever a passcode is set.
            return context.canEvaluatePolicy(.deviceOwnerAuthentication, error: nil)
        case "any", "multi":
            return canBiometric
        default:
            // iris and voice are not supported on iOS.
            return false
        }
    }

    // MARK: - Authentication

    private func handleAuthenticate(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
        let args = call.arguments as? [String: Any] ?? [:]
        let title = args["title"] as? String ?? "Authenticate"
        let description = args["description"] as? String
        let allowDeviceFallback = args["allowDeviceFallback"] as? Bool ?? false
        let timeoutSeconds = args["timeoutSeconds"] as? Int ?? 30

        // Like Android, iOS won't let us force a single biometric modality — the
        // OS presents whatever is enrolled. We can honor device-credential
        // (passcode) if requested via allowDeviceFallback or allowedTypes.
        let allowedTypes = args["allowedTypes"] as? [String] ?? []
        let allowCredential = allowDeviceFallback ||
            allowedTypes.contains("deviceCredentials") || allowedTypes.contains("any")

        let context = LAContext()
        activeContext = context

        // The localized reason is shown under the prompt title. iOS requires a
        // non-empty reason. We prefer the description, then the title.
        let reason = description ?? title

        // If the caller allows device credentials, use the policy that lets iOS
        // fall through to the passcode; otherwise stick to biometrics only.
        let policy: LAPolicy = allowCredential
            ? .deviceOwnerAuthentication
            : .deviceOwnerAuthenticationWithBiometrics

        // When we don't allow fallback we hide the built-in "Enter Password"
        // button so the sheet is biometrics-only.
        if !allowCredential {
            context.localizedFallbackTitle = ""
        }

        // First make sure we *can* evaluate; this gives a precise error code
        // (unavailable vs not-enrolled) before we ever show a sheet.
        var canError: NSError?
        guard context.canEvaluatePolicy(policy, error: &canError) else {
            self.activeContext = nil
            result(FlutterError(
                code: self.mapLAError(canError),
                message: canError?.localizedDescription ?? "Biometrics unavailable.",
                details: nil
            ))
            return
        }

        // Guard so we deliver the Flutter result exactly once even if the
        // timeout and the evaluate callback race.
        var settled = false
        let settleQueue = DispatchQueue.main

        // Arm a timeout that invalidates the context and reports a timeout.
        var timeoutWorkItem: DispatchWorkItem?
        if timeoutSeconds > 0 {
            let work = DispatchWorkItem { [weak self] in
                guard !settled else { return }
                settled = true
                self?.activeContext?.invalidate()
                self?.activeContext = nil
                result(FlutterError(
                    code: "BIOMETRIC_TIMEOUT",
                    message: "Authentication timed out.",
                    details: nil
                ))
            }
            timeoutWorkItem = work
            settleQueue.asyncAfter(
                deadline: .now() + .seconds(timeoutSeconds), execute: work
            )
        }

        context.evaluatePolicy(policy, localizedReason: reason) { [weak self] success, evalError in
            // LocalAuthentication calls us on a background queue; hop to main so
            // both the timeout and this callback mutate `settled` on one queue.
            settleQueue.async {
                guard !settled else { return }
                settled = true
                timeoutWorkItem?.cancel()
                self?.activeContext = nil

                if success {
                    let usedType: String
                    switch context.biometryType {
                    case .faceID: usedType = "face"
                    case .touchID: usedType = "fingerprint"
                    default: usedType = "any"
                    }
                    result([
                        "isSuccess": true,
                        "usedType": usedType,
                        "timestampMillis": Int(Date().timeIntervalSince1970 * 1000)
                    ] as [String: Any?])
                } else {
                    result(FlutterError(
                        code: self?.mapLAError(evalError as NSError?) ?? "BIOMETRIC_FAILED",
                        message: evalError?.localizedDescription ?? "Authentication failed.",
                        details: nil
                    ))
                }
                self?.emitStatus()
            }
        }
    }

    /// Map `LAError` codes onto the shared string codes used by Dart & Android.
    private func mapLAError(_ error: NSError?) -> String {
        guard let error = error else { return "BIOMETRIC_FAILED" }
        switch error.code {
        case LAError.biometryNotAvailable.rawValue,
             LAError.passcodeNotSet.rawValue:
            return "BIOMETRIC_UNAVAILABLE"
        case LAError.biometryNotEnrolled.rawValue:
            return "BIOMETRIC_NOT_ENROLLED"
        case LAError.biometryLockout.rawValue:
            return "BIOMETRIC_LOCKOUT"
        case LAError.userCancel.rawValue,
             LAError.systemCancel.rawValue,
             LAError.appCancel.rawValue,
             LAError.userFallback.rawValue:
            return "BIOMETRIC_CANCELED"
        default:
            return "BIOMETRIC_FAILED"
        }
    }

    // MARK: - FlutterStreamHandler (status stream)

    public func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink) -> FlutterError? {
        statusSink = events
        // Emit an initial snapshot right away.
        events(buildStatusMap())
        return nil
    }

    public func onCancel(withArguments arguments: Any?) -> FlutterError? {
        statusSink = nil
        return nil
    }

    private func emitStatus() {
        statusSink?(buildStatusMap())
    }
}
