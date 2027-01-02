package io.github.ccch1mneyyy.dsh_app.voice

import android.annotation.SuppressLint
import android.content.Context
import android.media.AudioFormat
import android.media.AudioRecord
import android.media.MediaRecorder
import android.util.Log
import kotlin.math.log10
import kotlin.math.max
import kotlin.math.sqrt

/** Largest file handled by the runner: one shared loaded model for the process. */
private object TinyAsrModels {
    @Volatile
    private var handle = 0L
    private val lock = Any()

    fun get(context: Context, threads: Int): Long {
        if (handle != 0L) return handle
        synchronized(lock) {
            if (handle != 0L) return handle
            val paths = TinyAsrStore.ensure(context)
            val loaded = TinyAsrNative.nativeLoad(paths.asr, paths.vad, paths.para, threads)
            if (loaded != 0L) handle = loaded
            return handle
        }
    }
}

/**
 * Captures 16 kHz mono audio on one worker thread and feeds it to TinyASR; all
 * native calls of the session stay on that thread. The model itself is loaded
 * once per process (about 120 MiB resident) and reused by later dictations.
 */
class TinyAsrRunner(
    private val context: Context,
    private val language: String,
    private val title: String?,
    private val description: String?,
    private val caption: String?,
    private val maxSeconds: Int,
    private val onLevel: (Double) -> Unit,
    private val onPartial: (String) -> Unit,
    private val onLimit: () -> Unit,
    private val onError: (Int) -> Unit,
) {
    @Volatile
    private var running = false

    @Volatile
    private var discarding = false

    @Volatile
    private var record: AudioRecord? = null

    @Volatile
    private var finalText: String? = null

    private var thread: Thread? = null
    private var session = 0L
    private val text = TinyAsrText()

    fun start(): Boolean {
        running = true
        thread = Thread({ run() }, "dsh-tinyasr").also { it.start() }
        return true
    }

    private fun run() {
        try {
            if (discarding || !running) return
            val pinned = runCatching { TinyAsrNative.nativePinBigCores() }.getOrDefault(0)
            val threads = if (pinned > 0) pinned.coerceAtMost(4) else 2
            val models = TinyAsrModels.get(context, threads)
            if (models == 0L) {
                Log.e(TAG, "model load failed: ${TinyAsrNative.nativeLastError()}")
                fail(ERROR_ENGINE)
                return
            }
            if (discarding || !running) return
            session = TinyAsrNative.nativeSessionNew(models, language, title, description, caption)
            if (session == 0L) {
                Log.e(TAG, "session failed: ${TinyAsrNative.nativeLastError()}")
                fail(ERROR_ENGINE)
                return
            }
            if (!openAudio()) {
                fail(ERROR_AUDIO)
                return
            }
            val chunk = ShortArray(SAMPLES_PER_CHUNK)
            val floats = FloatArray(SAMPLES_PER_CHUNK)
            val limit = maxSeconds.toLong() * SAMPLE_RATE
            var captured = 0L
            var lastPartial = ""
            while (running && !discarding) {
                val r = record ?: break
                val n = try {
                    r.read(chunk, 0, chunk.size)
                } catch (error: RuntimeException) {
                    if (running && !discarding) {
                        fail(ERROR_AUDIO)
                        return
                    }
                    break
                }
                if (!running || discarding) break
                if (n < 0) {
                    fail(ERROR_AUDIO)
                    return
                }
                if (n == 0) continue
                var sum = 0.0
                for (i in 0 until n) {
                    val s = chunk[i]
                    floats[i] = s / 32768f
                    sum += s.toDouble() * s
                }
                val pcm = if (n == floats.size) floats else floats.copyOf(n)
                val json = TinyAsrNative.nativePush(session, pcm)
                text.process(json)
                val shown = text.display
                if (shown.isNotEmpty() && shown != lastPartial) {
                    lastPartial = shown
                    onPartial(shown)
                }
                onLevel(levelOf(sum, n))
                captured += n
                if (captured >= limit) {
                    val reached = synchronized(this) {
                        if (!running) false else {
                            running = false
                            true
                        }
                    }
                    if (reached && !discarding) onLimit()
                    break
                }
            }
            if (!discarding && session != 0L) {
                val done = TinyAsrNative.nativeFinish(session)
                text.process(done)
                finalText = text.final()
            }
        } catch (error: Throwable) {
            if (!discarding) {
                Log.e(TAG, "capture failed", error)
                fail(ERROR_ENGINE)
            }
        } finally {
            closeAudio()
            val s = session
            session = 0L
            if (s != 0L) runCatching { TinyAsrNative.nativeFreeSession(s) }
        }
    }

    private fun fail(code: Int) {
        if (discarding) return
        onError(code)
    }

    /** Stops capturing, runs the full-context finish pass and returns the final text. */
    fun finish(): String {
        running = false
        runCatching { record?.stop() }
        val t = thread
        thread = null
        runCatching { t?.join() }
        return finalText ?: ""
    }

    /** Stops capturing and drops everything without a finish pass. */
    fun discard() {
        discarding = true
        running = false
        runCatching { record?.stop() }
        val t = thread
        thread = null
        runCatching { t?.join() }
        finalText = null
    }

    @SuppressLint("MissingPermission") // VoicePlugin checks RECORD_AUDIO first.
    private fun openAudio(): Boolean {
        val min = AudioRecord.getMinBufferSize(SAMPLE_RATE, AudioFormat.CHANNEL_IN_MONO, AudioFormat.ENCODING_PCM_16BIT)
        if (min <= 0) return false
        val sources = intArrayOf(MediaRecorder.AudioSource.VOICE_RECOGNITION, MediaRecorder.AudioSource.MIC)
        for (source in sources) {
            val r = runCatching {
                AudioRecord(
                    source,
                    SAMPLE_RATE,
                    AudioFormat.CHANNEL_IN_MONO,
                    AudioFormat.ENCODING_PCM_16BIT,
                    max(min, SAMPLE_RATE / 5 * 2), // at least 200 ms
                )
            }.getOrNull() ?: continue
            if (r.state != AudioRecord.STATE_INITIALIZED) {
                r.release()
                continue
            }
            val started = runCatching { r.startRecording() }.isSuccess &&
                r.recordingState == AudioRecord.RECORDSTATE_RECORDING
            if (!started) {
                r.release()
                continue
            }
            record = r
            return true
        }
        return false
    }

    private fun closeAudio() {
        val r = record
        record = null
        runCatching { r?.stop() }
        runCatching { r?.release() }
    }

    /** RMS in dBFS mapped from -50..-10 dB to 0..1. */
    private fun levelOf(sumOfSquares: Double, count: Int): Double {
        if (count <= 0) return 0.0
        val rms = sqrt(sumOfSquares / count) / 32768.0
        if (rms <= 0.0) return 0.0
        val db = 20 * log10(rms)
        return ((db + 50) / 40).coerceIn(0.0, 1.0)
    }

    companion object {
        private const val TAG = "TinyAsr"
        private const val SAMPLE_RATE = 16000
        private const val SAMPLES_PER_CHUNK = SAMPLE_RATE * 60 / 1000 // ~60 ms
        const val ERROR_AUDIO = 100
        const val ERROR_ENGINE = 101
    }
}
