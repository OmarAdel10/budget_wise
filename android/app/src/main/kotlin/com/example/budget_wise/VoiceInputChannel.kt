package com.example.budget_wise

import ai.moonshine.voice.JNI
import ai.moonshine.voice.Transcriber
import android.Manifest
import android.annotation.SuppressLint
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageManager
import android.media.AudioFormat
import android.media.AudioRecord
import android.media.MediaRecorder
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.InputStream
import java.security.MessageDigest
import java.util.concurrent.Executors
import kotlin.math.abs

internal class VoiceInputChannel(private val context: Context, messenger: BinaryMessenger) {
    private val channel = MethodChannel(messenger, "com.budget_wise/voice")
    private val main = Handler(Looper.getMainLooper())
    private val captureWorker = Executors.newSingleThreadExecutor()
    private val inferenceWorker = Executors.newSingleThreadExecutor()
    private var recognizer: Transcriber? = null // Inference worker only.
    private var capture: Capture? = null // Main thread only.
    private var processing: Inference? = null
    private var foreground = true
    private val screenOff = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) {
            cancel()
        }
    }

    init {
        context.registerReceiver(screenOff, IntentFilter(Intent.ACTION_SCREEN_OFF))
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "start" -> start(result)
                "level" -> {
                    val session = capture
                    if (session == null || session.failed) {
                        result.error("recording", null, null)
                    } else {
                        result.success(session.level)
                    }
                }
                "stop" -> finishCapture(result)
                "cancel" -> {
                    cancel()
                    result.success(null)
                }
                // The diagnostic entry point uses the same preprocessing and native inference.
                "evaluatePcm" -> {
                    val pcm = call.arguments as? ByteArray
                    if (!BuildConfig.DEBUG || pcm == null || pcm.size % 2 != 0 ||
                        pcm.size !in MIN_SAMPLES * 2..MAX_SAMPLES * 2) {
                        result.notImplemented()
                    } else {
                        val samples = ShortArray(pcm.size / 2) { index ->
                            ((pcm[index * 2].toInt() and 255) or
                                (pcm[index * 2 + 1].toInt() shl 8)).toShort()
                        }
                        if (processing != null || capture != null || !foreground) {
                            samples.fill(0)
                            result.error("busy", null, null)
                        } else {
                            val request = Inference(result)
                            processing = request
                            infer(request, samples, samples.size)
                        }
                    }
                }
                else -> result.notImplemented()
            }
        }
    }

    private class Inference(val result: MethodChannel.Result) {
        @Volatile var cancelled = false
    }

    private class Capture(val recorder: AudioRecord) {
        val samples = ShortArray(MAX_SAMPLES)
        var count = 0
        @Volatile var level = 0.0
        @Volatile var failed = false
        @Volatile var stopped = false

        fun stop() {
            if (stopped) return
            stopped = true
            // Unblocks a pending AudioRecord.read.
            runCatching { recorder.stop() }
        }
    }

    @SuppressLint("MissingPermission")
    private fun start(result: MethodChannel.Result) {
        if (!foreground || capture != null || processing != null) {
            result.error("busy", null, null)
            return
        }
        if (context.checkSelfPermission(Manifest.permission.RECORD_AUDIO) !=
            PackageManager.PERMISSION_GRANTED) {
            result.error("permission", null, null)
            return
        }
        val format = AudioFormat.ENCODING_PCM_16BIT
        val mono = AudioFormat.CHANNEL_IN_MONO
        try {
            val minBytes = AudioRecord.getMinBufferSize(SAMPLE_RATE, mono, format)
            check(minBytes > 0)
            val recorder = AudioRecord(
                MediaRecorder.AudioSource.VOICE_RECOGNITION, SAMPLE_RATE, mono, format,
                maxOf(minBytes, 3200),
            )
            val session = Capture(recorder)
            try {
                check(recorder.state == AudioRecord.STATE_INITIALIZED)
                recorder.startRecording()
                check(recorder.recordingState == AudioRecord.RECORDSTATE_RECORDING)
                captureWorker.execute { readAudio(session) }
            } catch (failure: Exception) {
                recorder.release()
                throw failure
            }
            capture = session
            // Prepare verified assets and warm the model while the user speaks.
            inferenceWorker.execute { runCatching { loadRecognizer() } }
            result.success(null)
        } catch (_: Exception) {
            result.error("recording", null, null)
        }
    }

    private fun readAudio(session: Capture) {
        try {
            while (!session.stopped && session.count < MAX_SAMPLES) {
                val read = session.recorder.read(
                    session.samples, session.count, minOf(640, MAX_SAMPLES - session.count),
                    AudioRecord.READ_BLOCKING,
                )
                if (read <= 0) {
                    session.failed = !session.stopped
                    break
                }
                var peak = 0
                for (i in session.count until session.count + read) {
                    peak = maxOf(peak, abs(session.samples[i].toInt()))
                }
                session.count += read
                session.level = peak / 32768.0
            }
        } catch (_: Exception) {
            session.failed = !session.stopped
        } finally {
            session.stop()
            session.recorder.release()
        }
    }

    private fun finishCapture(result: MethodChannel.Result) {
        val session = capture
        if (session == null) {
            result.error("recording", null, null)
            return
        }
        capture = null
        session.stop()
        val request = Inference(result)
        processing = request
        captureWorker.execute {
            main.post {
                if (request.cancelled || session.failed) {
                    session.samples.fill(0)
                    complete(request, if (request.cancelled) "cancelled" else "recording")
                } else {
                    infer(request, session.samples, session.count)
                }
            }
        }
    }

    private fun infer(request: Inference, pcm: ShortArray, count: Int) {
        if (count < MIN_SAMPLES) {
            pcm.fill(0)
            complete(request, "tooShort")
            return
        }
        inferenceWorker.execute {
            var code = "model"
            var value: Map<String, Any?>? = null
            try {
                if (!request.cancelled) {
                    val started = SystemClock.elapsedRealtime()
                    val engine = loadRecognizer()
                    val ready = SystemClock.elapsedRealtime()
                    if (!request.cancelled) {
                        code = "inference"
                        val samples = FloatArray(count) { pcm[it] / 32768f }
                        val text = try {
                            engine.transcribeWithoutStreaming(samples, SAMPLE_RATE)?.text()?.trim()
                                ?: error("Missing native transcript")
                        } finally {
                            samples.fill(0f)
                        }
                        value = mapOf(
                            "text" to text,
                            "initMs" to ready - started,
                            "inferenceMs" to SystemClock.elapsedRealtime() - ready,
                            "samples" to count,
                            "device" to android.os.Build.MODEL,
                            "api" to android.os.Build.VERSION.SDK_INT,
                            "abi" to android.os.Build.SUPPORTED_ABIS.firstOrNull(),
                        )
                    }
                }
            } catch (_: Exception) {
                // The Dart UI receives the phase only. No audio, transcript or path is logged.
            } catch (_: LinkageError) {
                code = "model"
            } finally {
                pcm.fill(0)
            }
            main.post { complete(request, code, value) }
        }
    }

    private fun complete(request: Inference, code: String, value: Map<String, Any?>? = null) {
        processing = null
        when {
            request.cancelled -> request.result.error("cancelled", null, null)
            value == null -> request.result.error(code, null, null)
            else -> request.result.success(value)
        }
    }

    fun resume() {
        foreground = true
    }

    fun pause() {
        foreground = false
        cancel()
    }

    private fun cancel() {
        processing?.cancelled = true
        capture?.let { session ->
            session.stop()
            captureWorker.execute { session.samples.fill(0) }
        }
        capture = null
    }

    fun close() {
        pause()
        context.unregisterReceiver(screenOff)
        channel.setMethodCallHandler(null)
        // Drain capture callbacks before closing the sole native model owner.
        captureWorker.execute {
            main.post {
                inferenceWorker.execute {
                    recognizer?.close()
                    recognizer = null
                }
                inferenceWorker.shutdown()
            }
        }
        captureWorker.shutdown()
    }

    private fun loadRecognizer(): Transcriber {
        recognizer?.let { return it }
        val root = File(context.noBackupFilesDir, MODEL)
        val staging = File(context.noBackupFilesDir, "$MODEL.tmp")
        val entries = context.assets.open("$MODEL/SHA256SUMS").bufferedReader().useLines { lines ->
            lines.associate {
                val (sha, name) = it.trim().split(Regex("\\s+"), limit = 2)
                require(sha.matches(Regex("[0-9a-f]{64}")) && name.matches(Regex("[a-z_.]+")))
                name to sha
            }
        }
        check(entries.isNotEmpty())
        fun valid(directory: File) = entries.all { (name, digest) ->
            val file = File(directory, name)
            file.isFile && file.inputStream().use(::sha256) == digest
        }
        if (!valid(root)) {
            staging.deleteRecursively()
            check(staging.mkdirs())
            try {
                for (name in entries.keys) {
                    context.assets.open("$MODEL/$name").use { source ->
                        File(staging, name).outputStream().use { source.copyTo(it) }
                    }
                }
                check(valid(staging))
                check(root.deleteRecursively() && staging.renameTo(root))
            } finally {
                staging.deleteRecursively()
            }
        }
        val engine = Transcriber()
        try {
            engine.loadFromFiles(root.absolutePath, JNI.MOONSHINE_MODEL_ARCH_TINY_STREAMING)
            check(engine.isLoaded)
        } catch (failure: Exception) {
            engine.close()
            throw failure
        }
        recognizer = engine
        return engine
    }

    private fun sha256(stream: InputStream): String {
        val digest = MessageDigest.getInstance("SHA-256")
        val buffer = ByteArray(64 * 1024)
        while (true) {
            val count = stream.read(buffer)
            if (count < 0) break
            digest.update(buffer, 0, count)
        }
        return digest.digest().joinToString("") { "%02x".format(it) }
    }

    companion object {
        private const val MODEL = "moonshine-ar-v1"
        private const val SAMPLE_RATE = 16_000
        private const val MIN_SAMPLES = SAMPLE_RATE / 2
        private const val MAX_SAMPLES = 30 * SAMPLE_RATE
    }
}
