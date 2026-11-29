package org.bodytmi.app

import android.content.Intent
import android.net.Uri
import android.os.Build
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

// A fragment activity: Health Connect's permission request needs it.
//
// A file opened with or shared to BodyTMI (a shared recipe) is read here
// and held until the unlocked app takes it over the channel; the app then
// shows the import preview. Nothing is imported without that confirmation.
class MainActivity : FlutterFragmentActivity() {
    private var channel: MethodChannel? = null
    private var pending: ByteArray? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        channel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "org.bodytmi.app/shared-file",
        ).also {
            it.setMethodCallHandler { call, result ->
                when (call.method) {
                    "take" -> {
                        result.success(pending)
                        pending = null
                    }
                    else -> result.notImplemented()
                }
            }
        }
        // Names of apps that write to Health Connect (step sources), shown
        // instead of package names. Only apps visible through the manifest's
        // Health Connect <queries> resolve; others return null.
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "org.bodytmi.app/app-labels",
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "label" -> {
                    val name = call.arguments as? String
                    result.success(
                        try {
                            if (name == null) null else packageManager
                                .getApplicationLabel(
                                    packageManager.getApplicationInfo(name, 0),
                                )
                                .toString()
                        } catch (e: Exception) {
                            null
                        },
                    )
                }
                else -> result.notImplemented()
            }
        }
        receive(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        if (receive(intent)) channel?.invokeMethod("available", null)
    }

    /** Reads the file of a VIEW or SEND intent; true when one was read. */
    private fun receive(intent: Intent?): Boolean {
        val uri: Uri? = when (intent?.action) {
            Intent.ACTION_VIEW -> intent.data
            Intent.ACTION_SEND ->
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                    intent.getParcelableExtra(Intent.EXTRA_STREAM, Uri::class.java)
                } else {
                    @Suppress("DEPRECATION")
                    intent.getParcelableExtra(Intent.EXTRA_STREAM)
                }
            else -> null
        }
        if (uri == null) return false
        // Handled once: a recreated activity must not import it again.
        intent!!.action = Intent.ACTION_MAIN
        intent.data = null
        pending = try {
            contentResolver.openInputStream(uri)?.use { input ->
                // One byte over the limit tells the app the file is too large.
                val limit = MAX_BYTES + 1
                val out = java.io.ByteArrayOutputStream()
                val buffer = ByteArray(64 * 1024)
                while (out.size() < limit) {
                    val n = input.read(buffer, 0, minOf(buffer.size, limit - out.size()))
                    if (n < 0) break
                    out.write(buffer, 0, n)
                }
                out.toByteArray()
            }
        } catch (e: Exception) {
            null
        }
        return pending != null
    }

    companion object {
        const val MAX_BYTES = 8 * 1024 * 1024
    }
}
