package org.bodytmi.app

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.ServiceInfo
import android.graphics.drawable.Icon
import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioManager
import android.media.MediaMetadata
import android.media.MediaPlayer
import android.media.session.MediaSession
import android.media.session.PlaybackState
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.PowerManager
import android.os.SystemClock

/**
 * One long audio file that keeps playing with the screen off or the app
 * locked: a guided practice, or audio to fall asleep to. A media foreground
 * service with lock-screen controls. The service knows nothing about the
 * profile; the app reads [status] when it is back in front.
 *
 * An optional delay runs before the audio (settling in; the position counts
 * up to zero). An optional stop time counts playing time only: the audio
 * repeats until then and fades out, so nothing sudden happens at the end.
 */
class BackgroundAudio : Service() {
    class Request(
        val tag: String,
        val file: String,
        val title: String,
        val position: Int,
        val delay: Long,
        val stopAfter: Long?,
        val labels: Map<String, String>,
        val answer: (Boolean) -> Unit,
    )

    private val main = Handler(Looper.getMainLooper())
    private lateinit var audio: AudioManager
    private lateinit var session: MediaSession
    private lateinit var lock: PowerManager.WakeLock
    private var request: Request? = null
    private var player: MediaPlayer? = null
    private var state = "starting"

    /** Delay still to wait, and when the current wait started. */
    private var delayLeft = 0L
    private var delaySince: Long? = null

    /** Playing time before the current stretch, and when that started. */
    private var played = 0L
    private var playingSince: Long? = null
    private var resumeOnFocus = false
    private var noisyRegistered = false

    private val attributes = AudioAttributes.Builder()
        .setUsage(AudioAttributes.USAGE_MEDIA)
        .setContentType(AudioAttributes.CONTENT_TYPE_MUSIC)
        .build()
    private val focus =
        AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN)
            .setAudioAttributes(attributes)
            .setOnAudioFocusChangeListener({ change ->
                when (change) {
                    AudioManager.AUDIOFOCUS_GAIN -> if (resumeOnFocus) resume()
                    AudioManager.AUDIOFOCUS_LOSS_TRANSIENT ->
                        if (state == "playing") pause(untilFocus = true)
                    AudioManager.AUDIOFOCUS_LOSS -> {
                        resumeOnFocus = false
                        if (state == "playing") pause()
                    }
                }
            }, main)
            .build()

    // Headphones unplugged or gone: never continue on the loudspeaker.
    private val noisy = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) = pause()
    }
    private val tick = Runnable { onTick() }
    private val idle = Runnable { finish("stopped") }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        current = this
        audio = getSystemService(AudioManager::class.java)
        lock = getSystemService(PowerManager::class.java)
            .newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "bodytmi:audio")
            .apply { setReferenceCounted(false) }
        session = MediaSession(this, "bodytmi").apply {
            setCallback(object : MediaSession.Callback() {
                override fun onPlay() = resume()
                override fun onPause() = pause()
                override fun onStop() = finish("stopped")
                override fun onCustomAction(action: String, extras: Bundle?) {
                    if (action == STOP) finish("stopped")
                }
            }, main)
        }
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            PLAY -> resume()
            PAUSE -> pause()
            STOP -> finish("stopped")
            else -> {
                val next = waiting
                waiting = null
                if (next != null) begin(next)
                else if (request == null) stopSelf()
            }
        }
        return START_NOT_STICKY
    }

    private fun begin(next: Request) {
        release()
        request = next
        state = "starting"
        delayLeft = next.delay
        delaySince = null
        played = 0
        playingSince = null
        resumeOnFocus = false
        session.setMetadata(
            MediaMetadata.Builder()
                .putString(MediaMetadata.METADATA_KEY_TITLE, next.title)
                .build(),
        )
        session.isActive = true
        show()
        val p = MediaPlayer()
        player = p
        try {
            p.setAudioAttributes(attributes)
            if (next.file.startsWith("/")) p.setDataSource(next.file)
            else p.setDataSource(this, Uri.parse(next.file))
            p.isLooping = next.stopAfter != null
            p.setOnPreparedListener {
                if (player !== p) return@setOnPreparedListener
                if (next.position > 0) p.seekTo(next.position)
                next.answer(true)
                resume()
            }
            p.setOnErrorListener { _, _, _ ->
                if (player === p) {
                    next.answer(false)
                    finish("failed")
                }
                true
            }
            p.setOnCompletionListener { if (player === p) finish("ended") }
            p.prepareAsync()
        } catch (e: Exception) {
            next.answer(false)
            finish("failed")
        }
    }

    private fun resume() {
        val p = player ?: return
        if (state == "playing") return
        resumeOnFocus = false
        if (audio.requestAudioFocus(focus) != AudioManager.AUDIOFOCUS_REQUEST_GRANTED) {
            // In a call, for example: stay paused rather than talk over it.
            state = "paused"
            show()
            return
        }
        main.removeCallbacks(idle)
        lock.acquire(MAX_LOCK)
        state = "playing"
        val now = SystemClock.elapsedRealtime()
        if (delayLeft > 0) delaySince = now else start(p, now)
        if (!noisyRegistered) {
            registerReceiver(noisy, IntentFilter(AudioManager.ACTION_AUDIO_BECOMING_NOISY))
            noisyRegistered = true
        }
        show()
        onTick()
    }

    private fun start(p: MediaPlayer, now: Long) {
        delaySince = null
        delayLeft = 0
        p.start()
        playingSince = now
    }

    private fun pause(untilFocus: Boolean = false) {
        if (state != "playing") return
        val now = SystemClock.elapsedRealtime()
        delaySince?.let { delayLeft = maxOf(0, delayLeft - (now - it)) }
        delaySince = null
        played = playedNow()
        playingSince = null
        player?.let { if (it.isPlaying) it.pause() }
        state = "paused"
        resumeOnFocus = untilFocus
        main.removeCallbacks(tick)
        // A forgotten pause does not stay in the notifications for ever.
        main.postDelayed(idle, IDLE)
        if (lock.isHeld) lock.release()
        show()
    }

    private fun playedNow(): Long =
        played + (playingSince?.let { SystemClock.elapsedRealtime() - it } ?: 0)

    private fun onTick() {
        main.removeCallbacks(tick)
        val p = player ?: return
        if (state != "playing") return
        val now = SystemClock.elapsedRealtime()
        delaySince?.let {
            val left = delayLeft - (now - it)
            if (left > 0) {
                main.postDelayed(tick, minOf(left, 1000))
                return
            }
            start(p, now)
            show()
        }
        val stopAfter = request?.stopAfter
        if (stopAfter != null) {
            val left = stopAfter - playedNow()
            if (left <= 0) return finish("ended")
            val fade = minOf(FADE, stopAfter / 4)
            val share = if (left < fade) left.toFloat() / fade else 1f
            p.setVolume(share * share, share * share)
            main.postDelayed(tick, if (left < fade + 1000) 100 else 1000)
        }
    }

    private fun positionNow(): Int {
        val r = request ?: return 0
        val waited = delaySince?.let { SystemClock.elapsedRealtime() - it } ?: 0
        if (delayLeft > 0) return -maxOf(0, delayLeft - waited).toInt()
        if (state == "starting") return r.position
        return try {
            player?.currentPosition ?: 0
        } catch (e: IllegalStateException) {
            0
        }
    }

    private fun describe(): Map<String, Any?>? {
        val r = request ?: return null
        return mapOf(
            "tag" to r.tag,
            "title" to r.title,
            "state" to state,
            "positionMilliseconds" to positionNow(),
            "remainingMilliseconds" to
                r.stopAfter?.let { maxOf(0, it - playedNow()) },
        )
    }

    private fun finish(how: String) {
        val length = try {
            player?.duration ?: 0
        } catch (e: IllegalStateException) {
            0
        }
        val timed = request?.stopAfter != null
        last = describe()?.let {
            it + mapOf("state" to how) +
                if (how == "ended" && !timed && length > 0) {
                    mapOf("positionMilliseconds" to length)
                } else {
                    emptyMap()
                }
        }
        // Kept if the phone closes the app before it is opened again; only
        // the session and how far it got, no title.
        last?.takeIf { it["tag"] != SLEEP_TAG }?.let {
            getSharedPreferences(PREFS, MODE_PRIVATE).edit()
                .putString("tag", it["tag"] as String)
                .putString("state", how)
                .putInt("position", it["positionMilliseconds"] as Int)
                .apply()
        }
        release()
        request = null
        stopForeground(STOP_FOREGROUND_REMOVE)
        stopSelf()
        if (current === this) current = null
    }

    private fun release() {
        main.removeCallbacks(tick)
        main.removeCallbacks(idle)
        player?.release()
        player = null
        audio.abandonAudioFocusRequest(focus)
        if (noisyRegistered) unregisterReceiver(noisy)
        noisyRegistered = false
        if (lock.isHeld) lock.release()
    }

    // A practice belongs to its screen; audio for sleep plays on.
    override fun onTaskRemoved(rootIntent: Intent?) {
        if (request?.tag != SLEEP_TAG) finish("stopped")
    }

    override fun onDestroy() {
        if (request != null) finish("stopped")
        session.release()
        super.onDestroy()
    }

    /** The media notification, which also carries the lock-screen controls. */
    private fun show() {
        val r = request ?: return
        val playing = state != "paused"
        fun label(key: String) = r.labels[key] ?: key
        session.setPlaybackState(
            PlaybackState.Builder()
                .setActions(
                    PlaybackState.ACTION_STOP or PlaybackState.ACTION_PLAY_PAUSE or
                        if (playing) PlaybackState.ACTION_PAUSE else PlaybackState.ACTION_PLAY,
                )
                .addCustomAction(
                    PlaybackState.CustomAction.Builder(
                        STOP,
                        label("stop"),
                        android.R.drawable.ic_menu_close_clear_cancel,
                    ).build(),
                )
                .setState(
                    if (playing) PlaybackState.STATE_PLAYING else PlaybackState.STATE_PAUSED,
                    maxOf(0, positionNow()).toLong(),
                    if (playing && delayLeft == 0L) 1f else 0f,
                )
                .build(),
        )
        val manager = getSystemService(NotificationManager::class.java)
        manager.createNotificationChannel(
            NotificationChannel(CHANNEL, label("channel"), NotificationManager.IMPORTANCE_LOW),
        )
        fun action(name: String, icon: Int, text: String) = Notification.Action.Builder(
            Icon.createWithResource(this, icon),
            text,
            PendingIntent.getService(
                this,
                name.hashCode(),
                Intent(this, BackgroundAudio::class.java).setAction(name),
                PendingIntent.FLAG_IMMUTABLE,
            ),
        ).build()
        val notification = Notification.Builder(this, CHANNEL)
            .setSmallIcon(R.drawable.ic_notification)
            .setContentTitle(r.title)
            .setOngoing(playing)
            .setShowWhen(false)
            .setContentIntent(
                PendingIntent.getActivity(
                    this,
                    0,
                    Intent(this, MainActivity::class.java),
                    PendingIntent.FLAG_IMMUTABLE,
                ),
            )
            .addAction(
                if (playing) {
                    action(PAUSE, android.R.drawable.ic_media_pause, label("pause"))
                } else {
                    action(PLAY, android.R.drawable.ic_media_play, label("play"))
                },
            )
            .addAction(
                action(STOP, android.R.drawable.ic_menu_close_clear_cancel, label("stop")),
            )
            .setStyle(
                Notification.MediaStyle()
                    .setMediaSession(session.sessionToken)
                    .setShowActionsInCompactView(0, 1),
            )
            .build()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            startForeground(
                NOTIFICATION,
                notification,
                ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PLAYBACK,
            )
        } else {
            startForeground(NOTIFICATION, notification)
        }
    }

    companion object {
        const val SLEEP_TAG = "sleep"
        private const val PLAY = "org.bodytmi.app.audio.PLAY"
        private const val PAUSE = "org.bodytmi.app.audio.PAUSE"
        private const val STOP = "org.bodytmi.app.audio.STOP"
        private const val CHANNEL = "audio"
        private const val PREFS = "background-audio"
        private const val NOTIFICATION = 7001
        private const val FADE = 30_000L
        private const val IDLE = 10 * 60_000L
        private const val MAX_LOCK = 24 * 3600_000L

        private var waiting: Request? = null
        private var current: BackgroundAudio? = null

        /** How the last playback ended, until the next one starts. */
        private var last: Map<String, Any?>? = null

        fun start(context: Context, request: Request) {
            waiting?.answer?.invoke(false)
            waiting = request
            last = null
            context.getSharedPreferences(PREFS, MODE_PRIVATE).edit().clear().apply()
            try {
                context.startForegroundService(
                    Intent(context, BackgroundAudio::class.java),
                )
            } catch (e: Exception) {
                waiting = null
                request.answer(false)
            }
        }

        fun status(context: Context): Map<String, Any?>? {
            waiting?.let {
                return mapOf(
                    "tag" to it.tag,
                    "title" to it.title,
                    "state" to "starting",
                    "positionMilliseconds" to
                        if (it.delay > 0) -it.delay.toInt() else it.position,
                    "remainingMilliseconds" to it.stopAfter,
                )
            }
            return current?.describe() ?: last ?: stored(context)
        }

        private fun stored(context: Context): Map<String, Any?>? {
            val p = context.getSharedPreferences(PREFS, MODE_PRIVATE)
            val tag = p.getString("tag", null) ?: return null
            return mapOf(
                "tag" to tag,
                "title" to "",
                "state" to p.getString("state", "stopped"),
                "positionMilliseconds" to p.getInt("position", 0),
                "remainingMilliseconds" to null,
            )
        }

        private fun of(tag: String?) =
            current?.takeIf { it.request?.tag == tag }

        fun pause(tag: String?) = of(tag)?.pause()
        fun resume(tag: String?) = of(tag)?.resume()
        fun stop(tag: String?) = of(tag)?.finish("stopped")
    }
}
