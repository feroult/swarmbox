package dev.swarmbox.app

import android.os.Build
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

// A FragmentActivity: local_auth's biometric prompt (the step-up before a risky command) needs one.
class MainActivity : FlutterFragmentActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // The Android version, for Settings › Language: Android 13+ (API 33) chooses an app's language itself.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "dev.swarmbox.app/system").setMethodCallHandler { call, result ->
            if (call.method == "sdkInt") result.success(Build.VERSION.SDK_INT) else result.notImplemented()
        }
    }
}
