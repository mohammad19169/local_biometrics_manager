package com.solax.umer.local_biometrics_manager

import android.app.Activity
import android.content.Context
import android.content.pm.PackageManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import androidx.annotation.NonNull
import androidx.biometric.BiometricManager
import androidx.biometric.BiometricPrompt
import androidx.core.content.ContextCompat
import androidx.fragment.app.FragmentActivity

import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.embedding.engine.plugins.activity.ActivityAware
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.MethodChannel.MethodCallHandler
import io.flutter.plugin.common.MethodChannel.Result

import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel

/**
 * Android implementation of the local_biometrics_manager plugin.
 *
 * Responsibilities:
 *  - answer capability/status queries via [BiometricManager]
 *  - run authentication via [BiometricPrompt] (which uses the strong
 *    system-provided crypto/hardware where available)
 *  - stream status changes back to Dart over an [EventChannel]
 *
 * Threading: Flutter method-channel callbacks arrive on the platform (main)
 * thread and BiometricPrompt also calls back on the main thread, so most of the
 * work stays there. The coroutine scope is kept for any off-main work (e.g.
 * gathering hardware info) and is cancelled in [onDetachedFromEngine].
 */
class LocalBiometricsManagerPlugin :
    FlutterPlugin, MethodCallHandler, ActivityAware, EventChannel.StreamHandler {

    private lateinit var methodChannel: MethodChannel
    private lateinit var eventChannel: EventChannel
    private lateinit var applicationContext: Context

    private var activity: Activity? = null
    private var statusSink: EventChannel.EventSink? = null

    // Keep a handle on the running prompt so cancelAuthentication() can dismiss
    // it. Cleared as soon as a result (success/error) is delivered.
    private var activePrompt: BiometricPrompt? = null

    private val mainHandler = Handler(Looper.getMainLooper())
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Default)

    // A timeout guard for the current attempt, if the request set one.
    private var timeoutRunnable: Runnable? = null

    // region FlutterPlugin

    override fun onAttachedToEngine(@NonNull binding: FlutterPlugin.FlutterPluginBinding) {
        applicationContext = binding.applicationContext
        methodChannel = MethodChannel(binding.binaryMessenger, "local_biometrics_manager/methods")
        methodChannel.setMethodCallHandler(this)
        eventChannel = EventChannel(binding.binaryMessenger, "local_biometrics_manager/status")
        eventChannel.setStreamHandler(this)
    }

    override fun onDetachedFromEngine(@NonNull binding: FlutterPlugin.FlutterPluginBinding) {
        methodChannel.setMethodCallHandler(null)
        eventChannel.setStreamHandler(null)
        clearTimeout()
        scope.cancel()
    }

    // endregion

    // region ActivityAware — BiometricPrompt needs a FragmentActivity

    override fun onAttachedToActivity(binding: ActivityPluginBinding) {
        activity = binding.activity
    }

    override fun onReattachedToActivityForConfigChanges(binding: ActivityPluginBinding) {
        // Re-bind after a rotation so the prompt keeps working across config
        // changes without the caller doing anything.
        activity = binding.activity
    }

    override fun onDetachedFromActivityForConfigChanges() {
        activity = null
    }

    override fun onDetachedFromActivity() {
        activity = null
    }

    // endregion

    // region EventChannel — status stream

    override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
        statusSink = events
        // Push an initial snapshot immediately so subscribers get current state.
        events?.success(buildStatusMap())
    }

    override fun onCancel(arguments: Any?) {
        statusSink = null
    }

    /** Emit a fresh status snapshot to any active stream listener. */
    private fun emitStatus() {
        val sink = statusSink ?: return
        mainHandler.post { sink.success(buildStatusMap()) }
    }

    // endregion

    // region MethodCallHandler

    override fun onMethodCall(@NonNull call: MethodCall, @NonNull result: Result) {
        when (call.method) {
            "getBiometricStatus" -> result.success(buildStatusMap())
            "isBiometricSupported" -> {
                val type = call.argument<String>("type") ?: "any"
                result.success(isTypeSupported(type))
            }
            "cancelAuthentication" -> {
                cancelActivePrompt()
                result.success(null)
            }
            "authenticate" -> handleAuthenticate(call, result)
            else -> result.notImplemented()
        }
    }

    // endregion

    // region Status / capability queries

    private fun biometricManager() = BiometricManager.from(applicationContext)

    /**
     * Maps AndroidX's canAuthenticate() result to our simple availability +
     * enrolment booleans. We check the strong-or-weak authenticator set so that
     * face/iris (often "weak") are also considered.
     */
    private fun buildStatusMap(): Map<String, Any?> {
        val bm = biometricManager()
        val authenticators = BiometricManager.Authenticators.BIOMETRIC_WEAK or
            BiometricManager.Authenticators.BIOMETRIC_STRONG
        val canAuth = bm.canAuthenticate(authenticators)

        val isAvailable = canAuth == BiometricManager.BIOMETRIC_SUCCESS
        val isEnrolled = canAuth != BiometricManager.BIOMETRIC_ERROR_NONE_ENROLLED &&
            canAuth != BiometricManager.BIOMETRIC_ERROR_NO_HARDWARE

        return mapOf(
            "isAvailable" to isAvailable,
            "availableTypes" to availableTypes(),
            "isEnrolled" to (canAuth == BiometricManager.BIOMETRIC_SUCCESS),
            "lockoutStatus" to mapOf(
                "isLockedOut" to (canAuth == BiometricManager.BIOMETRIC_ERROR_HW_UNAVAILABLE),
                "isPermanentLockout" to false,
                "remainingSeconds" to null
            ),
            "hardwareInfo" to buildHardwareInfo()
        )
    }

    /**
     * Best-effort list of the biometric types the hardware exposes. Android
     * does not report the exact modality through BiometricManager, so we infer
     * it from PackageManager feature flags.
     */
    private fun availableTypes(): List<String> {
        val pm = applicationContext.packageManager
        val types = mutableListOf<String>()
        if (pm.hasSystemFeature(PackageManager.FEATURE_FINGERPRINT)) {
            types.add("fingerprint")
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            if (pm.hasSystemFeature(PackageManager.FEATURE_FACE)) types.add("face")
            if (pm.hasSystemFeature(PackageManager.FEATURE_IRIS)) types.add("iris")
        }
        if (types.size > 1) types.add("multi")
        return types
    }

    private fun buildHardwareInfo(): Map<String, Any?> {
        val pm = applicationContext.packageManager
        return mapOf(
            "hasFingerprintSensor" to pm.hasSystemFeature(PackageManager.FEATURE_FINGERPRINT),
            "hasFaceSensor" to (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q &&
                pm.hasSystemFeature(PackageManager.FEATURE_FACE)),
            "hasIrisSensor" to (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q &&
                pm.hasSystemFeature(PackageManager.FEATURE_IRIS)),
            // Enrolment-aware signals (unlike the has*Sensor hardware flags).
            "canAuthenticateStrong" to (biometricManager().canAuthenticate(
                BiometricManager.Authenticators.BIOMETRIC_STRONG
            ) == BiometricManager.BIOMETRIC_SUCCESS),
            "canAuthenticateWeak" to (biometricManager().canAuthenticate(
                BiometricManager.Authenticators.BIOMETRIC_WEAK
            ) == BiometricManager.BIOMETRIC_SUCCESS),
            "deviceModel" to Build.MODEL,
            "osVersion" to Build.VERSION.RELEASE,
            "androidSdkInt" to Build.VERSION.SDK_INT
        )
    }

    private fun isTypeSupported(type: String): Boolean {
        val pm = applicationContext.packageManager
        return when (type) {
            "fingerprint" -> pm.hasSystemFeature(PackageManager.FEATURE_FINGERPRINT)
            "face" -> Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q &&
                pm.hasSystemFeature(PackageManager.FEATURE_FACE)
            "iris" -> Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q &&
                pm.hasSystemFeature(PackageManager.FEATURE_IRIS)
            "deviceCredentials" -> true // every locked device has a credential
            "voice" -> false // not supported by the Android biometric stack
            "any", "multi" ->
                biometricManager().canAuthenticate(
                    BiometricManager.Authenticators.BIOMETRIC_WEAK
                ) == BiometricManager.BIOMETRIC_SUCCESS
            else -> false
        }
    }

    // endregion

    // region Authentication

    private fun handleAuthenticate(call: MethodCall, result: Result) {
        val fragmentActivity = activity as? FragmentActivity
        if (fragmentActivity == null) {
            // BiometricPrompt requires a FragmentActivity. FlutterActivity is
            // one, so this only happens in unusual embeddings.
            result.error(
                "BIOMETRIC_FAILED",
                "Plugin needs a FragmentActivity to show the prompt.",
                null
            )
            return
        }

        val title = call.argument<String>("title") ?: "Authenticate"
        val subtitle = call.argument<String>("subtitle")
        val description = call.argument<String>("description")
        val allowDeviceFallback = call.argument<Boolean>("allowDeviceFallback") ?: false
        val requireConfirmation = call.argument<Boolean>("requireConfirmation") ?: true
        val timeoutSeconds = call.argument<Int>("timeoutSeconds") ?: 30
        val uiConfig = call.argument<Map<String, Any?>>("uiConfig")
        val negativeText = (uiConfig?.get("negativeButtonText") as? String) ?: "Cancel"

        // `allowedTypes` cannot force a single biometric modality on Android —
        // BiometricPrompt only exposes authenticator *classes*, not face-vs-
        // fingerprint. The one part we can honor is device-credential: allow it
        // if the caller asked via allowDeviceFallback OR listed it here.
        val allowedTypes = call.argument<List<String>>("allowedTypes") ?: emptyList()
        val allowCredential = allowDeviceFallback ||
            allowedTypes.contains("deviceCredentials") || allowedTypes.contains("any")

        // Guard against double delivery: BiometricPrompt callbacks can fire more
        // than once in edge cases, but a Flutter Result may be used only once.
        var settled = false
        fun settleSuccess(map: Map<String, Any?>) {
            if (settled) return
            settled = true
            clearTimeout()
            activePrompt = null
            result.success(map)
        }
        fun settleError(code: String, message: String) {
            if (settled) return
            settled = true
            clearTimeout()
            activePrompt = null
            result.error(code, message, null)
        }

        val executor = ContextCompat.getMainExecutor(applicationContext)
        val callback = object : BiometricPrompt.AuthenticationCallback() {
            override fun onAuthenticationSucceeded(res: BiometricPrompt.AuthenticationResult) {
                settleSuccess(
                    mapOf(
                        "isSuccess" to true,
                        // Android does not tell us the exact modality used, so
                        // we report "any" — callers that need specifics can read
                        // availableTypes from the status.
                        "usedType" to "any",
                        "timestampMillis" to System.currentTimeMillis()
                    )
                )
                emitStatus()
            }

            override fun onAuthenticationError(errorCode: Int, errString: CharSequence) {
                settleError(mapErrorCode(errorCode), errString.toString())
                emitStatus()
            }

            override fun onAuthenticationFailed() {
                // A single non-matching finger/face. Not terminal — the prompt
                // stays up and the user can retry — so we do NOT settle here.
            }
        }

        val prompt = BiometricPrompt(fragmentActivity, executor, callback)
        activePrompt = prompt

        val builder = BiometricPrompt.PromptInfo.Builder()
            .setTitle(title)
            .setConfirmationRequired(requireConfirmation)
        subtitle?.let { builder.setSubtitle(it) }
        description?.let { builder.setDescription(it) }

        // Device-credential fallback and a negative button are mutually
        // exclusive in the AndroidX API, so pick one based on the request.
        if (allowCredential) {
            val allowed = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                BiometricManager.Authenticators.BIOMETRIC_WEAK or
                    BiometricManager.Authenticators.DEVICE_CREDENTIAL
            } else {
                BiometricManager.Authenticators.BIOMETRIC_WEAK
            }
            builder.setAllowedAuthenticators(allowed)
            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.R) {
                // Older devices can't combine the two flags, so fall back to a
                // biometrics-only prompt with a visible negative button.
                builder.setNegativeButtonText(negativeText)
            }
        } else {
            builder.setNegativeButtonText(negativeText)
        }

        armTimeout(timeoutSeconds) {
            // On timeout, dismiss the prompt and report a timeout result.
            cancelActivePrompt()
            settleError("BIOMETRIC_TIMEOUT", "Authentication timed out.")
        }

        try {
            prompt.authenticate(builder.build())
        } catch (e: Exception) {
            settleError("BIOMETRIC_FAILED", e.message ?: "Unable to start prompt.")
        }
    }

    private fun cancelActivePrompt() {
        activePrompt?.cancelAuthentication()
        activePrompt = null
    }

    /**
     * Translate AndroidX BiometricPrompt error codes into our stable string
     * codes shared with Dart and iOS.
     */
    private fun mapErrorCode(code: Int): String = when (code) {
        BiometricPrompt.ERROR_NO_BIOMETRICS -> "BIOMETRIC_NOT_ENROLLED"
        BiometricPrompt.ERROR_NO_DEVICE_CREDENTIAL -> "BIOMETRIC_NOT_ENROLLED"
        BiometricPrompt.ERROR_HW_NOT_PRESENT,
        BiometricPrompt.ERROR_HW_UNAVAILABLE -> "BIOMETRIC_UNAVAILABLE"
        BiometricPrompt.ERROR_LOCKOUT,
        BiometricPrompt.ERROR_LOCKOUT_PERMANENT -> "BIOMETRIC_LOCKOUT"
        BiometricPrompt.ERROR_USER_CANCELED,
        BiometricPrompt.ERROR_NEGATIVE_BUTTON,
        BiometricPrompt.ERROR_CANCELED -> "BIOMETRIC_CANCELED"
        BiometricPrompt.ERROR_TIMEOUT -> "BIOMETRIC_TIMEOUT"
        else -> "BIOMETRIC_FAILED"
    }

    // endregion

    // region Timeout helpers

    private fun armTimeout(seconds: Int, onTimeout: () -> Unit) {
        clearTimeout()
        if (seconds <= 0) return
        val runnable = Runnable { onTimeout() }
        timeoutRunnable = runnable
        mainHandler.postDelayed(runnable, seconds * 1000L)
    }

    private fun clearTimeout() {
        timeoutRunnable?.let { mainHandler.removeCallbacks(it) }
        timeoutRunnable = null
    }

    // endregion
}
