package org.bodytmi.app

import android.content.Intent
import android.media.AudioAttributes
import android.media.MediaMetadataRetriever
import android.media.MediaPlayer
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.OpenableColumns
import android.view.WindowManager
import androidx.activity.result.contract.ActivityResultContracts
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

    // Meditation audio (D23): your own files are linked, never copied. A
    // picked document keeps a persistable read permission so the link
    // works after a restart; its length and SHA-256 are read once.
    private var pickResult: MethodChannel.Result? = null
    private val players = mutableMapOf<String, MediaPlayer>()
    private val main = Handler(Looper.getMainLooper())
    private val openAudio =
        registerForActivityResult(ActivityResultContracts.OpenDocument()) { uri ->
            val result = pickResult ?: return@registerForActivityResult
            pickResult = null
            if (uri == null) {
                result.success(null)
                return@registerForActivityResult
            }
            try {
                contentResolver.takePersistableUriPermission(
                    uri,
                    Intent.FLAG_GRANT_READ_URI_PERMISSION,
                )
            } catch (e: SecurityException) {
                // Some providers grant only this session; the link may
                // need relinking later.
            }
            Thread {
                val info = describe(uri)
                main.post { result.success(info) }
            }.start()
        }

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
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "org.bodytmi.app/audio",
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "pick" -> {
                    pickResult?.success(null)
                    pickResult = result
                    openAudio.launch(arrayOf("audio/*"))
                }
                "probe" -> {
                    val uri = Uri.parse(call.argument<String>("file")!!)
                    Thread {
                        val ms = lengthOf(uri)
                        main.post { result.success(ms) }
                    }.start()
                }
                "play" -> play(
                    call.argument<String>("player")!!,
                    call.argument<String>("file")!!,
                    call.argument<Int>("positionMilliseconds") ?: 0,
                    result,
                )
                "pause" -> {
                    players[call.argument<String>("player")!!]?.let {
                        if (it.isPlaying) it.pause()
                    }
                    result.success(null)
                }
                "stop" -> {
                    players.remove(call.argument<String>("player")!!)?.release()
                    result.success(null)
                }
                // Long audio plays in its own service, so it goes on with the
                // screen off (BackgroundAudio).
                "startLong" -> {
                    var answered = false
                    BackgroundAudio.start(
                        this,
                        BackgroundAudio.Request(
                            tag = call.argument<String>("tag")!!,
                            file = call.argument<String>("file")!!,
                            title = call.argument<String>("title")!!,
                            position = call.argument<Int>("positionMilliseconds") ?: 0,
                            delay = (call.argument<Number>("delayMilliseconds") ?: 0).toLong(),
                            stopAfter = call.argument<Number>("stopAfterMilliseconds")?.toLong(),
                            labels = call.argument<Map<String, String>>("labels") ?: emptyMap(),
                        ) { ok ->
                            if (!answered) {
                                answered = true
                                result.success(ok)
                            }
                        },
                    )
                }
                "longStatus" -> result.success(BackgroundAudio.status(this))
                "pauseLong" -> {
                    BackgroundAudio.pause(call.argument<String>("tag"))
                    result.success(null)
                }
                "resumeLong" -> {
                    BackgroundAudio.resume(call.argument<String>("tag"))
                    result.success(null)
                }
                "stopLong" -> {
                    BackgroundAudio.stop(call.argument<String>("tag"))
                    result.success(null)
                }
                "keepScreenOn" -> {
                    if (call.arguments == true) {
                        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                    } else {
                        window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                    }
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
        receive(intent)
    }

    override fun onDestroy() {
        for (p in players.values) p.release()
        players.clear()
        super.onDestroy()
    }

    /** Name, length and SHA-256 of a picked audio document. */
    private fun describe(uri: Uri): Map<String, Any?> {
        var name: String? = null
        try {
            contentResolver.query(
                uri,
                arrayOf(OpenableColumns.DISPLAY_NAME),
                null,
                null,
                null,
            )?.use { if (it.moveToFirst()) name = it.getString(0) }
        } catch (e: Exception) {
        }
        val sha = try {
            val digest = java.security.MessageDigest.getInstance("SHA-256")
            contentResolver.openInputStream(uri)?.use { input ->
                val buffer = ByteArray(256 * 1024)
                while (true) {
                    val n = input.read(buffer)
                    if (n < 0) break
                    digest.update(buffer, 0, n)
                }
            }
            digest.digest().joinToString("") { "%02x".format(it) }
        } catch (e: Exception) {
            null
        }
        return mapOf(
            "file" to uri.toString(),
            "name" to (name ?: uri.lastPathSegment ?: "audio"),
            "durationMilliseconds" to lengthOf(uri),
            "sha256" to sha,
        )
    }

    /** The audio's length, or null when the file cannot be read. */
    private fun lengthOf(uri: Uri): Long? {
        val r = MediaMetadataRetriever()
        return try {
            if (uri.scheme == null) r.setDataSource(uri.toString())
            else r.setDataSource(this, uri)
            r.extractMetadata(MediaMetadataRetriever.METADATA_KEY_DURATION)
                ?.toLongOrNull()
        } catch (e: Exception) {
            null
        } finally {
            r.release()
        }
    }

    /** Plays [file] (a content URI or a path) on the named player. */
    private fun play(
        player: String,
        file: String,
        position: Int,
        result: MethodChannel.Result,
    ) {
        players.remove(player)?.release()
        val p = MediaPlayer()
        players[player] = p
        var answered = false
        fun answer(ok: Boolean) {
            if (answered) return
            answered = true
            result.success(ok)
        }
        try {
            p.setAudioAttributes(
                AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_MEDIA)
                    .setContentType(AudioAttributes.CONTENT_TYPE_MUSIC)
                    .build(),
            )
            if (file.startsWith("/")) p.setDataSource(file)
            else p.setDataSource(this, Uri.parse(file))
            p.setOnPreparedListener {
                if (players[player] !== p) return@setOnPreparedListener answer(false)
                if (position > 0) it.seekTo(position)
                it.start()
                answer(true)
            }
            p.setOnErrorListener { _, _, _ ->
                if (players[player] === p) players.remove(player)
                p.release()
                answer(false)
                true
            }
            p.setOnCompletionListener {
                if (players[player] === p) players.remove(player)
                p.release()
            }
            p.prepareAsync()
        } catch (e: Exception) {
            if (players[player] === p) players.remove(player)
            p.release()
            answer(false)
        }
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
