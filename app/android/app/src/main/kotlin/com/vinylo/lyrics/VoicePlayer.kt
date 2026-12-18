package com.vinylo.lyrics

import android.content.Context
import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioManager
import android.media.MediaDataSource
import android.media.MediaPlayer
import android.os.Build
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/**
 * Plays a word the natural voice made (a WAV file in memory) while other music gets quieter.
 *
 * Channel `vinylo/voice`: play(bytes) answers when the sound has ended or was stopped; stop.
 */
class VoicePlayer(context: Context, messenger: BinaryMessenger) {
    private val audio = context.getSystemService(Context.AUDIO_SERVICE) as AudioManager
    private val attributes = AudioAttributes.Builder()
        .setUsage(AudioAttributes.USAGE_MEDIA)
        .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
        .build()
    private val onFocus = AudioManager.OnAudioFocusChangeListener { }
    private var request: AudioFocusRequest? = null

    private var player: MediaPlayer? = null
    private var playing: MethodChannel.Result? = null

    init {
        MethodChannel(messenger, "vinylo/voice").setMethodCallHandler { call, result ->
            when (call.method) {
                "play" -> play(call.arguments as ByteArray, result)
                "stop" -> { stop(); result.success(null) }
                else -> result.notImplemented()
            }
        }
    }

    private fun play(wav: ByteArray, result: MethodChannel.Result) {
        stop()
        val p = MediaPlayer()
        player = p
        playing = result
        try {
            p.setAudioAttributes(attributes)
            p.setDataSource(Sound(wav))
            p.setOnCompletionListener { if (player === p) stop() }
            p.setOnErrorListener { _, what, extra ->
                if (player === p) end { it.error("failed", "player error $what/$extra", null) }
                true
            }
            p.setOnPreparedListener {
                if (player === p) {
                    focus()
                    p.start()
                }
            }
            p.prepareAsync()
        } catch (e: Exception) {
            end { it.error("failed", e.message, null) }
        }
    }

    fun stop() = end { it.success(null) }

    private fun end(answer: (MethodChannel.Result) -> Unit) {
        val p = player ?: return
        val r = playing
        player = null
        playing = null
        p.release()
        unfocus()
        r?.let(answer)
    }

    @Suppress("DEPRECATION")
    private fun focus() {
        val gain = AudioManager.AUDIOFOCUS_GAIN_TRANSIENT_MAY_DUCK
        if (Build.VERSION.SDK_INT >= 26) {
            val r = request ?: AudioFocusRequest.Builder(gain)
                .setAudioAttributes(attributes)
                .setOnAudioFocusChangeListener(onFocus)
                .build().also { request = it }
            audio.requestAudioFocus(r)
        } else {
            audio.requestAudioFocus(onFocus, AudioManager.STREAM_MUSIC, gain)
        }
    }

    @Suppress("DEPRECATION")
    private fun unfocus() {
        if (Build.VERSION.SDK_INT >= 26) request?.let { audio.abandonAudioFocusRequest(it) }
        else audio.abandonAudioFocus(onFocus)
    }

    private class Sound(private val bytes: ByteArray) : MediaDataSource() {
        override fun getSize() = bytes.size.toLong()
        override fun readAt(position: Long, buffer: ByteArray, offset: Int, size: Int): Int {
            if (position >= bytes.size) return -1
            val n = minOf(size, bytes.size - position.toInt())
            System.arraycopy(bytes, position.toInt(), buffer, offset, n)
            return n
        }
        override fun close() {}
    }
}
