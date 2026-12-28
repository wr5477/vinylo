package com.vinylo.lyrics

import android.app.SearchManager
import android.content.ActivityNotFoundException
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.media.MediaMetadata
import android.media.session.MediaController
import android.media.session.MediaSessionManager
import android.media.session.PlaybackState
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.provider.MediaStore
import android.provider.Settings
import android.view.KeyEvent
import androidx.media3.session.SessionToken
import android.service.notification.NotificationListenerService
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream

/**
 * Exists only so the user can grant notification access, which is what lets the app read other
 * apps' media sessions. Notifications themselves are ignored.
 */
class MediaListenerService : NotificationListenerService()

/**
 * Follows whatever music app is playing through the system media sessions, and controls it.
 * Spotify is preferred when several apps have a session and none is playing, and is the app
 * asked first to play a song. Channels: `vinylo/media_session` (methods) and
 * `vinylo/media_session/state` (one map per change, or `{none: true}` when nothing plays).
 */
class MediaSessionBridge(private val context: Context, messenger: BinaryMessenger) {
    private val main = Handler(Looper.getMainLooper())
    private val manager = context.getSystemService(MediaSessionManager::class.java)
    private val component = ComponentName(context, MediaListenerService::class.java)
    private var sink: EventChannel.EventSink? = null
    private var listening = false
    private val callbacks = mutableMapOf<MediaController, MediaController.Callback>()
    private var current: MediaController? = null
    private val sessionsListener = MediaSessionManager.OnActiveSessionsChangedListener { update(it ?: emptyList()) }

    init {
        MethodChannel(messenger, "vinylo/media_session").setMethodCallHandler { call, result ->
            when (call.method) {
                "hasAccess" -> result.success(hasAccess())
                "openAccessSettings" -> { openAccessSettings(); result.success(null) }
                "start" -> try {
                    start()
                    result.success(null)
                } catch (e: SecurityException) {
                    result.error("no_access", e.message, null)
                }
                "stop" -> { stop(); result.success(null) }
                "play", "pause", "next", "previous", "seek" -> {
                    val c = current ?: return@setMethodCallHandler result.error("no_session", "nothing is playing", null)
                    val controls = c.transportControls
                    // Apple Music for Android (7.1, 12/2026) ignores transport controls but takes
                    // media keys. PLAY and PAUSE keys say which, so sending both ways is safe.
                    when (call.method) {
                        "play" -> { controls.play(); press(c, KeyEvent.KEYCODE_MEDIA_PLAY) }
                        "pause" -> { controls.pause(); press(c, KeyEvent.KEYCODE_MEDIA_PAUSE) }
                        "next" -> press(c, KeyEvent.KEYCODE_MEDIA_NEXT)
                        "previous" -> press(c, KeyEvent.KEYCODE_MEDIA_PREVIOUS)
                        "seek" -> {
                            val ms = (call.argument<Number>("positionMs") ?: 0).toLong()
                            controls.seekTo(ms)
                            if (c.packageName == APPLE_MUSIC) seekByMedia3(c, ms)
                        }
                    }
                    result.success(null)
                }
                // QA #115: the music app repeats the song itself. Media sessions have no repeat
                // command of their own; AndroidX / Media3 sessions (Spotify, YouTube Music, …) take
                // this custom action, others ignore it.
                "repeat" -> {
                    val c = current ?: return@setMethodCallHandler result.success(null)
                    val mode = if (call.argument<Boolean>("one") == true) 1 else 0 // REPEAT_MODE_ONE / NONE
                    try {
                        c.transportControls.sendCustomAction(
                            "android.support.v4.media.session.action.SET_REPEAT_MODE",
                            Bundle().apply { putInt("android.support.v4.media.session.action.ARGUMENT_REPEAT_MODE", mode) },
                        )
                    } catch (_: Exception) {}
                    result.success(null)
                }
                "playFromSearch" -> playFromSearch(
                    call.argument<String>("query") ?: "",
                    call.argument<String>("title"),
                    call.argument<String>("artist"),
                    call.argument<String>("album"),
                    call.argument<String>("package"),
                    call.argument<Boolean>("only") == true,
                    result,
                )
                "openApp" -> result.success(openApp(call.argument<String>("package")))
                "openSearch" -> result.success(openSearch(call.argument<String>("package"), call.argument<String>("url")))
                "artwork" -> result.success(artwork(call.argument<String>("title")))
                else -> result.notImplemented()
            }
        }
        EventChannel(messenger, "vinylo/media_session/state").setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
                sink = events
                emit()
            }

            override fun onCancel(arguments: Any?) {
                sink = null
            }
        })
    }

    private fun hasAccess(): Boolean {
        val enabled = Settings.Secure.getString(context.contentResolver, "enabled_notification_listeners") ?: return false
        return enabled.split(':').any { ComponentName.unflattenFromString(it)?.packageName == context.packageName }
    }

    private fun openAccessSettings() {
        val detail = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            Intent(Settings.ACTION_NOTIFICATION_LISTENER_DETAIL_SETTINGS)
                .putExtra(Settings.EXTRA_NOTIFICATION_LISTENER_COMPONENT_NAME, component.flattenToString())
        } else null
        for (intent in listOfNotNull(detail, Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS))) {
            try {
                context.startActivity(intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                return
            } catch (_: ActivityNotFoundException) {
            }
        }
    }

    private fun start() {
        if (listening) return
        update(manager.getActiveSessions(component))
        manager.addOnActiveSessionsChangedListener(sessionsListener, component, main)
        listening = true
    }

    fun stop() {
        if (listening) manager.removeOnActiveSessionsChangedListener(sessionsListener)
        listening = false
        callbacks.forEach { (c, cb) -> c.unregisterCallback(cb) }
        callbacks.clear()
        current = null
    }

    /** Keeps a callback on every session (except this app's) and re-picks the one to follow. */
    /** Apple Music 7.1 takes a seek from the system's player but not the platform's from other
     *  apps: the same seek through a Media3 controller (2026-12-28, to be confirmed). */
    private fun seekByMedia3(c: MediaController, ms: Long) {
        val main = Handler(Looper.getMainLooper())
        val run = java.util.concurrent.Executor { main.post(it) }
        try {
            val token = SessionToken.createSessionToken(context, c.sessionToken)
            token.addListener({
                try {
                    val built = androidx.media3.session.MediaController.Builder(context, token.get()).buildAsync()
                    built.addListener({
                        try {
                            val m = built.get()
                            m.seekTo(ms)
                            main.postDelayed({ m.release() }, 2000)
                        } catch (e: Exception) {
                            android.util.Log.w("Vinylo", "media3 seek: $e")
                        }
                    }, run)
                } catch (e: Exception) {
                    android.util.Log.w("Vinylo", "media3 token: $e")
                }
            }, run)
        } catch (e: Exception) {
            android.util.Log.w("Vinylo", "media3: $e")
        }
    }

    /** A media key down and up, as a headset or the system's media buttons send it. */
    private fun press(c: MediaController, code: Int) {
        c.dispatchMediaButtonEvent(KeyEvent(KeyEvent.ACTION_DOWN, code))
        c.dispatchMediaButtonEvent(KeyEvent(KeyEvent.ACTION_UP, code))
    }

    private fun update(sessions: List<MediaController>) {
        val others = sessions.filter { it.packageName != context.packageName }
        val gone = callbacks.keys.filter { old -> others.none { it.sessionToken == old.sessionToken } }
        gone.forEach { callbacks.remove(it)?.let(it::unregisterCallback) }
        for (c in others) {
            if (callbacks.keys.any { it.sessionToken == c.sessionToken }) continue
            val cb = object : MediaController.Callback() {
                override fun onPlaybackStateChanged(state: PlaybackState?) = changed()
                override fun onMetadataChanged(metadata: MediaMetadata?) = changed()
                override fun onSessionDestroyed() = changed()
            }
            c.registerCallback(cb, main)
            callbacks[c] = cb
        }
        changed()
    }

    /**
     * Follows the app that is playing (Spotify when several are); otherwise stays with the last one
     * while it has a session, then prefers Spotify's session.
     */
    private fun changed() {
        val sessions = callbacks.keys.sortedByDescending { it.packageName == SPOTIFY }
        val playing = sessions.firstOrNull { it.playbackState?.state == PlaybackState.STATE_PLAYING }
        val stillThere = current?.let { c -> sessions.firstOrNull { it.sessionToken == c.sessionToken } }
        current = playing ?: stillThere ?: sessions.firstOrNull { it.metadata != null }
        emit()
    }

    private fun emit() {
        val s = sink ?: return
        val c = current
        val md = c?.metadata
        val title = md?.getString(MediaMetadata.METADATA_KEY_TITLE) ?: md?.getString(MediaMetadata.METADATA_KEY_DISPLAY_TITLE)
        if (c == null || md == null || title.isNullOrBlank()) {
            s.success(mapOf("none" to true))
            return
        }
        val st = c.playbackState
        val actions = st?.actions ?: 0L
        val updated = st?.lastPositionUpdateTime ?: 0L
        s.success(mapOf(
            "package" to c.packageName,
            "app" to appLabel(c.packageName),
            "title" to title,
            "artist" to (md.getString(MediaMetadata.METADATA_KEY_ARTIST)
                ?: md.getString(MediaMetadata.METADATA_KEY_ALBUM_ARTIST)
                ?: md.getString(MediaMetadata.METADATA_KEY_DISPLAY_SUBTITLE) ?: ""),
            "album" to md.getString(MediaMetadata.METADATA_KEY_ALBUM),
            // The app's own id for the track (Spotify: spotify:track:…). Titles can change with the
            // app's display language; the id does not.
            "mediaId" to md.getString(MediaMetadata.METADATA_KEY_MEDIA_ID),
            "durationMs" to md.getLong(MediaMetadata.METADATA_KEY_DURATION),
            "positionMs" to (st?.position ?: 0L),
            // How long ago the position was measured, so Dart can extrapolate from the right moment.
            "ageMs" to (if (updated > 0) SystemClock.elapsedRealtime() - updated else 0L),
            "speed" to (st?.playbackSpeed ?: 1f).toDouble(),
            "playing" to (st?.state == PlaybackState.STATE_PLAYING),
            "canSeek" to (actions and PlaybackState.ACTION_SEEK_TO != 0L),
            "canSkip" to (actions and (PlaybackState.ACTION_SKIP_TO_NEXT or PlaybackState.ACTION_SKIP_TO_PREVIOUS) != 0L),
            "hasArt" to (md.getBitmap(MediaMetadata.METADATA_KEY_ALBUM_ART) != null || md.getBitmap(MediaMetadata.METADATA_KEY_ART) != null),
        ))
    }

    private fun appLabel(pkg: String): String = try {
        val pm = context.packageManager
        pm.getApplicationLabel(pm.getApplicationInfo(pkg, 0)).toString()
    } catch (_: Exception) {
        pkg
    }

    /** The current album art as JPEG, at most 640 px, or null. */
    private fun artwork(title: String?): ByteArray? {
        val md = current?.metadata ?: return null
        val playing = md.getString(MediaMetadata.METADATA_KEY_TITLE) ?: md.getString(MediaMetadata.METADATA_KEY_DISPLAY_TITLE)
        if (title != null && playing != title) return null
        val art = md.getBitmap(MediaMetadata.METADATA_KEY_ALBUM_ART) ?: md.getBitmap(MediaMetadata.METADATA_KEY_ART) ?: return null
        val scale = minOf(1f, 640f / maxOf(art.width, art.height))
        val bmp = if (scale < 1f) Bitmap.createScaledBitmap(art, (art.width * scale).toInt(), (art.height * scale).toInt(), true) else art
        return ByteArrayOutputStream().use { out ->
            bmp.compress(Bitmap.CompressFormat.JPEG, 88, out)
            out.toByteArray()
        }
    }

    /**
     * Asks a music app to find and play [query] ("artist title"), the request voice assistants use.
     * The followed session is asked first; otherwise the app [pkg] (the last one used), then
     * Spotify, then any app. With [only] (the app the user chose) no other app is tried: when it
     * cannot play from a search it is just opened ("opened"), for the user to find the song there.
     */
    private companion object {
        const val SPOTIFY = "com.spotify.music"
        const val APPLE_MUSIC = "com.apple.android.music"
    }

    /**
     * With [title] the search says it is a song (title + artist), not free text: "Coldplay Viva La
     * Vida" alone made Apple Music play the album "Viva La Vida" from its first track. With [album]
     * (and the album in [query]) Apple Music plays that release: "BIGBANG 하루하루" alone played the
     * acoustic version, "BIGBANG 하루하루 Stand Up - EP" plays the original.
     */
    private fun searchExtras(query: String, title: String?, artist: String?, album: String?): Bundle = Bundle().apply {
        putString(SearchManager.QUERY, query)
        if (title.isNullOrBlank()) {
            putString(MediaStore.EXTRA_MEDIA_FOCUS, "vnd.android.cursor.item/*")
        } else {
            putString(MediaStore.EXTRA_MEDIA_FOCUS, MediaStore.Audio.Media.ENTRY_CONTENT_TYPE)
            putString(MediaStore.EXTRA_MEDIA_TITLE, title)
            if (!artist.isNullOrBlank()) putString(MediaStore.EXTRA_MEDIA_ARTIST, artist)
            if (!album.isNullOrBlank()) putString(MediaStore.EXTRA_MEDIA_ALBUM, album)
        }
    }

    /** "직접 찾기": opens [pkg] (else the app being followed) for the user to find the song there. */
    /** Opens [url] (the app's search link) in [pkg] only; false when that app does not take it. */
    private fun openSearch(pkg: String?, url: String?): Boolean {
        val p = pkg ?: current?.packageName ?: return false
        if (url == null) return false
        return try {
            context.startActivity(Intent(Intent.ACTION_VIEW, android.net.Uri.parse(url)).setPackage(p).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
            true
        } catch (_: Exception) {
            false
        }
    }

    private fun openApp(pkg: String?): Boolean {
        val p = pkg ?: current?.packageName ?: return false
        val launch = context.packageManager.getLaunchIntentForPackage(p) ?: return false
        return try {
            context.startActivity(launch.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
            true
        } catch (_: Exception) {
            false
        }
    }

    private fun playFromSearch(query: String, title: String?, artist: String?, album: String?, pkg: String?, only: Boolean, result: MethodChannel.Result) {
        val extras = searchExtras(query, title, artist, album)
        val c = current
        // Apple Music's session says it plays from search but does nothing (7.1, 12/2026): its
        // intent instead.
        if (c != null && (pkg == null || c.packageName == pkg) && c.packageName != APPLE_MUSIC &&
            (c.playbackState?.actions ?: 0L) and PlaybackState.ACTION_PLAY_FROM_SEARCH != 0L) {
            c.transportControls.playFromSearch(query, extras)
            return result.success("session")
        }
        val target = pkg ?: c?.packageName
        val tries = if (only && pkg != null) listOf(pkg) else listOf(target, SPOTIFY, null).distinct()
        for (p in tries) {
            val intent = Intent(MediaStore.INTENT_ACTION_MEDIA_PLAY_FROM_SEARCH)
                .putExtras(extras)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            if (p != null) intent.setPackage(p)
            try {
                context.startActivity(intent)
                return result.success("intent")
            } catch (_: ActivityNotFoundException) {
            }
        }
        if (only && pkg != null) {
            val launch = context.packageManager.getLaunchIntentForPackage(pkg)
            if (launch != null) {
                context.startActivity(launch.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                return result.success("opened")
            }
            return result.error("not_installed", "$pkg is not installed", null)
        }
        result.error("no_app", "no music app can play from search", null)
    }
}
