package com.vinylo.lyrics

import android.Manifest
import android.annotation.SuppressLint
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.media.AudioFormat
import android.media.AudioRecord
import android.media.MediaRecorder
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.os.ParcelFileDescriptor
import android.os.SystemClock
import android.speech.RecognitionListener
import android.speech.RecognitionService
import android.speech.RecognizerIntent
import android.speech.SpeechRecognizer
import android.util.Log
import androidx.annotation.RequiresApi
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.LinkedBlockingDeque
import java.util.concurrent.TimeUnit
import kotlin.concurrent.thread
import kotlin.math.log10
import kotlin.math.sqrt

/**
 * The quiz's microphone on Android 13 and later. The app holds the microphone itself and hands the
 * sound to the phone's recognizer through a pipe. The recognizer then has no microphone to open, so
 * there is no start sound, and what is said while one hearing ends and the next begins waits in
 * [audio] instead of being lost. Nothing is written to storage.
 *
 * One hearing goes on for as long as the language and the hints stay the same, across questions:
 * loading a recognizer can take seconds.
 *
 * Channel `vinylo/ear`: start(language, hints), mute(on), stop; back come words(texts, settled) for
 * each stretch of speech, level and lost.
 */
class SpeechEar(private val context: Context, messenger: BinaryMessenger) {
    private val main = Handler(Looper.getMainLooper())
    private val channel = MethodChannel(messenger, "vinylo/ear")
    private val audio = LinkedBlockingDeque<ByteArray>()

    @Volatile private var mic: Mic? = null
    @Volatile private var muted = false
    private var hearing: Hearing? = null
    private var fails = 0

    /** Languages the phone has no offline recognizer for. The others start at once and need no network. */
    private val online = mutableSetOf<String>()

    init {
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "start" -> result.success(start(call.argument<String>("language")!!, call.argument<List<String>>("hints") ?: emptyList()))
                "mute" -> { muted = call.argument<Boolean>("on") == true; result.success(null) }
                "stop" -> { stop(); result.success(null) }
                else -> result.notImplemented()
            }
        }
    }

    private fun start(language: String, hints: List<String>): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU || !SpeechRecognizer.isRecognitionAvailable(context)) return false
        if (context.checkSelfPermission(Manifest.permission.RECORD_AUDIO) != PackageManager.PERMISSION_GRANTED) return false
        if (mic != null && hearing?.hears(language, hints) == true) return true
        hush()
        fails = 0
        if (mic == null) mic = Mic().also { it.begin() }
        listen(language, hints)
        return true
    }

    @RequiresApi(Build.VERSION_CODES.TIRAMISU)
    private fun listen(language: String, hints: List<String>) {
        hearing = Hearing(language, hints).also {
            try {
                it.open()
            } catch (e: Exception) {
                Log.w(TAG, "could not start", e)
                lost()
            }
        }
    }

    private fun hush() {
        hearing?.close()
        hearing = null
        audio.clear()
    }

    fun stop() {
        hush()
        mic?.on = false
        mic = null
    }

    private fun lost() {
        stop()
        channel.invokeMethod("lost", null)
    }

    private inner class Mic {
        @Volatile var on = true

        @SuppressLint("MissingPermission") // checked in start()
        fun begin() = thread(name = "quiz-mic") {
            var record: AudioRecord? = null
            try {
                val least = AudioRecord.getMinBufferSize(RATE, AudioFormat.CHANNEL_IN_MONO, AudioFormat.ENCODING_PCM_16BIT)
                record = AudioRecord(MediaRecorder.AudioSource.VOICE_RECOGNITION, RATE, AudioFormat.CHANNEL_IN_MONO, AudioFormat.ENCODING_PCM_16BIT, maxOf(least, CHUNK * 8))
                record.startRecording()
                check(record.recordingState == AudioRecord.RECORDSTATE_RECORDING) { "the microphone is taken" }
                var n = 0
                while (on) {
                    val chunk = ByteArray(CHUNK)
                    val got = record.read(chunk, 0, CHUNK)
                    if (got < 0) error("read $got")
                    if (muted) chunk.fill(0)
                    audio.offer(if (got == CHUNK) chunk else chunk.copyOf(got))
                    while (audio.size > KEEP) audio.poll()
                    if (++n % 2 == 0) {
                        val level = loudness(chunk, got)
                        main.post { if (on) channel.invokeMethod("level", level) }
                    }
                }
            } catch (e: Exception) {
                Log.w(TAG, "microphone", e)
                main.post { if (on) lost() }
            } finally {
                try { record?.stop() } catch (_: IllegalStateException) {}
                record?.release()
            }
        }

        /** 0 (a quiet room) to 1 (a loud voice). */
        private fun loudness(pcm: ByteArray, size: Int): Double {
            var sum = 0.0
            for (i in 0 until size - 1 step 2) {
                val s = (pcm[i + 1].toInt() shl 8) or (pcm[i].toInt() and 0xff)
                sum += (s * s).toDouble()
            }
            val db = 20 * log10(sqrt(sum / maxOf(1, size / 2)).coerceAtLeast(1.0) / 32768)
            return ((db + 55) / 40).coerceIn(0.0, 1.0)
        }
    }

    /** One session of the recognizer. It ends by itself after a silence, and another takes over. */
    @RequiresApi(Build.VERSION_CODES.TIRAMISU)
    private inner class Hearing(private val language: String, private val hints: List<String>) : RecognitionListener {
        private var recognizer: SpeechRecognizer? = null
        private var read: ParcelFileDescriptor? = null
        @Volatile private var open = true
        private val since = SystemClock.elapsedRealtime()

        fun hears(language: String, hints: List<String>) = language == this.language && hints == this.hints

        fun open() {
            val (from, to) = ParcelFileDescriptor.createPipe()
            read = from
            thread(name = "quiz-ear") {
                try {
                    ParcelFileDescriptor.AutoCloseOutputStream(to).use { out ->
                        while (open) audio.poll(100, TimeUnit.MILLISECONDS)?.let(out::write)
                    }
                } catch (_: java.io.IOException) {
                    // The recognizer stopped reading: its end comes as a callback.
                }
            }
            val google = context.packageManager.queryIntentServices(Intent(RecognitionService.SERVICE_INTERFACE), 0)
                .firstOrNull { it.serviceInfo.packageName == GOOGLE }?.serviceInfo
            recognizer = (if (google == null) SpeechRecognizer.createSpeechRecognizer(context)
                else SpeechRecognizer.createSpeechRecognizer(context, ComponentName(google.packageName, google.name))).also {
                it.setRecognitionListener(this)
                it.startListening(Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH).apply {
                    putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM)
                    putExtra(RecognizerIntent.EXTRA_LANGUAGE, language)
                    putExtra(RecognizerIntent.EXTRA_PARTIAL_RESULTS, true)
                    putExtra(RecognizerIntent.EXTRA_MAX_RESULTS, 5)
                    putExtra(RecognizerIntent.EXTRA_PREFER_OFFLINE, language !in online)
                    putStringArrayListExtra(RecognizerIntent.EXTRA_BIASING_STRINGS, ArrayList(hints))
                    putExtra(RecognizerIntent.EXTRA_AUDIO_SOURCE, from)
                    putExtra(RecognizerIntent.EXTRA_AUDIO_SOURCE_CHANNEL_COUNT, 1)
                    putExtra(RecognizerIntent.EXTRA_AUDIO_SOURCE_ENCODING, AudioFormat.ENCODING_PCM_16BIT)
                    putExtra(RecognizerIntent.EXTRA_AUDIO_SOURCE_SAMPLING_RATE, RATE)
                    putExtra(RecognizerIntent.EXTRA_SEGMENTED_SESSION, RecognizerIntent.EXTRA_AUDIO_SOURCE)
                })
            }
        }

        fun close() {
            if (!open) return
            open = false
            recognizer?.cancel()
            recognizer?.destroy()
            try { read?.close() } catch (_: java.io.IOException) {}
        }

        private fun words(results: Bundle?, settled: Boolean) {
            val texts = results?.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION)?.filter { it.isNotBlank() }
            if (!open || texts.isNullOrEmpty()) return
            fails = 0
            channel.invokeMethod("words", mapOf("texts" to texts, "settled" to settled))
        }

        private fun again() {
            if (!open) return
            close()
            if (SystemClock.elapsedRealtime() - since > 2000) fails = 0 else fails++
            if (fails > 5) return lost()
            main.postDelayed({ if (hearing === this) listen(language, hints) }, fails * 200L)
        }

        override fun onPartialResults(results: Bundle?) = words(results, false)
        override fun onSegmentResults(results: Bundle) = words(results, true)
        override fun onEndOfSegmentedSession() = again()
        override fun onResults(results: Bundle?) { words(results, true); again() }

        override fun onError(error: Int) {
            if (!open) return
            Log.i(TAG, "ended with $error")
            when (error) {
                SpeechRecognizer.ERROR_LANGUAGE_NOT_SUPPORTED, SpeechRecognizer.ERROR_LANGUAGE_UNAVAILABLE ->
                    if (online.add(language)) again() else lost()
                SpeechRecognizer.ERROR_INSUFFICIENT_PERMISSIONS -> lost()
                else -> again()
            }
        }

        override fun onReadyForSpeech(params: Bundle?) {}
        override fun onBeginningOfSpeech() {}
        override fun onRmsChanged(rmsdB: Float) {}
        override fun onBufferReceived(buffer: ByteArray?) {}
        override fun onEndOfSpeech() {}
        override fun onEvent(eventType: Int, params: Bundle?) {}
    }

    private companion object {
        const val TAG = "SpeechEar"
        const val GOOGLE = "com.google.android.tts"
        const val RATE = 16000
        const val CHUNK = 1280 // 40 ms
        const val KEEP = 250 // 10 s
    }
}
