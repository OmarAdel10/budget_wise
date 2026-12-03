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
import android.os.Build
import android.util.Log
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
    private val diagnostics = VoiceLog()
    private var initializationMs: Long? = null // Inference worker only.
    private val captureWorker = Executors.newSingleThreadExecutor()
    private val inferenceWorker = Executors.newSingleThreadExecutor()
    private var recognizer: Transcriber? = null // Inference worker only.
    private var capture: Capture? = null // Main thread only.
    private var processing: Inference? = null
    private var foreground = true
    private val screenOff = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) {
            cancel("screen_off")
        }
    }

    init {
        context.registerReceiver(screenOff, IntentFilter(Intent.ACTION_SCREEN_OFF))
        channel.setMethodCallHandler { call, result ->
            val id = (call.arguments as? String)?.takeIf { SESSION_ID.matches(it) }
            when (call.method) {
                "configureDiagnostics" -> {
                    if (BuildConfig.DEBUG) {
                        diagnostics.performance = call.argument<Boolean>("performance") == true
                        diagnostics.transcripts = call.argument<Boolean>("transcripts") == true
                        diagnostics.rawTranscripts = call.argument<Boolean>("raw_transcripts") == true
                        diagnostics.enabled = true
                        diagnostics.event("Voice", "startup.ready") {
                            mapOf("version" to BuildConfig.VERSION_NAME, "build_mode" to "debug",
                                "device" to Build.MODEL, "api" to Build.VERSION.SDK_INT,
                                "abi" to Build.SUPPORTED_ABIS.firstOrNull(), "available" to true,
                                "microphone_granted" to (context.checkSelfPermission(Manifest.permission.RECORD_AUDIO) ==
                                    PackageManager.PERMISSION_GRANTED), "runtime" to RUNTIME,
                                "verbose_parser" to call.argument<Boolean>("verbose_parser"),
                                "financial" to call.argument<Boolean>("financial"),
                                "transcripts" to diagnostics.transcripts, "raw_transcripts" to diagnostics.rawTranscripts,
                                "performance" to diagnostics.performance)
                        }
                    }
                    result.success(null)
                }
                "diagnosticLogs" -> {
                    diagnostics.forward(call.arguments as? List<*>)
                    result.success(null)
                }
                "start" -> if (id == null) result.error("recording", null, null) else start(result, id)
                "level" -> {
                    val session = capture
                    if (session == null || session.failed) {
                        result.error("recording", null, null)
                    } else {
                        result.success(session.level)
                    }
                }
                "stop" -> finishCapture(result, id)
                "cancel" -> {
                    if (id != null) cancel("dart_request", id)
                    result.success(null)
                }
                // The diagnostic entry point uses the same preprocessing and native inference.
                "evaluatePcm" -> {
                    val pcm = call.argument<ByteArray>("pcm")
                    val benchmarkId = call.argument<String>("session")?.takeIf { SESSION_ID.matches(it) }
                    if (!BuildConfig.DEBUG || pcm == null || pcm.size % 2 != 0 ||
                        pcm.size !in MIN_SAMPLES * 2..MAX_SAMPLES * 2) {
                        diagnostics.event("Benchmark", "pcm.rejected", benchmarkId, Log.WARN) {
                            mapOf("reason" to "invalid_pcm16_size")
                        }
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
                            val request = Inference(result, benchmarkId)
                            processing = request
                            infer(request, samples, samples.size)
                        }
                    }
                }
                else -> result.notImplemented()
            }
        }
    }

    private class Inference(val result: MethodChannel.Result, val id: String?) {
        @Volatile var cancelled = false
    }

    private class Capture(val recorder: AudioRecord, val id: String?) {
        val samples = ShortArray(MAX_SAMPLES)
        var count = 0
        val started = SystemClock.elapsedRealtime()
        var chunks = 0
        var failures = 0
        var squares = 0.0
        var silent = 0
        var clipped = 0
        var peak = 0
        var nextLog = started + 1000
        fun stats(): Map<String, Any?> = mapOf(
            "duration_ms" to ((count * 1000L) / SAMPLE_RATE),
            "samples" to count, "bytes" to count * 2, "chunks" to chunks,
            "rms" to if (count == 0) 0.0 else kotlin.math.sqrt(squares / count) / 32768.0,
            "peak" to (peak / 32768.0), "silent_sample_ratio" to if (count == 0) null else silent.toDouble() / count,
            "clipped_samples" to clipped, "read_failures" to failures,
        )
        @Volatile var level = 0.0
        @Volatile var failed = false
        @Volatile var stopped = false

        fun stop(): Throwable? {
            if (stopped) return null
            stopped = true
            // Unblocks a pending AudioRecord.read.
            return runCatching { recorder.stop() }.exceptionOrNull()
        }
    }

    @SuppressLint("MissingPermission")
    private fun start(result: MethodChannel.Result, id: String?) {
        val started = SystemClock.elapsedRealtime()
        diagnostics.event("Audio", "recording.requested", id)
        if (!foreground || capture != null || processing != null) {
            diagnostics.event("Audio", "recording.rejected", id, Log.WARN) { mapOf("reason" to "busy_or_background") }
            result.error("busy", null, null)
            return
        }
        if (context.checkSelfPermission(Manifest.permission.RECORD_AUDIO) !=
            PackageManager.PERMISSION_GRANTED) {
            diagnostics.event("Audio", "permission.denied", id, Log.WARN)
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
            val session = Capture(recorder, id)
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
            diagnostics.event("Audio", "recording.started", id) {
                mapOf("sample_rate" to recorder.sampleRate, "channels" to recorder.channelCount,
                    "encoding" to recorder.audioFormat, "format" to "PCM16",
                    "minimum_buffer_bytes" to minBytes, "requested_buffer_bytes" to maxOf(minBytes, 3200),
                    "buffer_frames" to recorder.bufferSizeInFrames, "max_samples" to MAX_SAMPLES,
                    "recorder_init_ms" to (SystemClock.elapsedRealtime() - started).takeIf { diagnostics.performance })
            }
            inferenceWorker.execute {
                diagnostics.event("Model", "warmup.started", id) { mapOf("capture_stopped" to session.stopped) }
                runCatching { loadRecognizer(id) }.onFailure {
                    diagnostics.event("Model", "warmup.failed", id, Log.WARN, it) {
                        mapOf("reason" to "model_preparation", "retry" to "at_inference")
                    }
                }
            }
            result.success(null)
        } catch (failure: Exception) {
            diagnostics.event("Audio", "recorder.initialization_failed", id, Log.ERROR, failure) {
                mapOf("reason" to "audio_record_initialization", "recoverable" to true)
            }
            val detail = voiceFailure(failure, VoiceFailure.AUDIO_INIT)
            result.error("recording", detail.message, detail.details(id))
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
                    if (session.failed) {
                        session.failures++
                        diagnostics.event("Audio", "capture.read_failed", session.id, Log.ERROR) {
                            mapOf("native_code" to read, "recoverable" to true)
                        }
                    }
                    break
                }
                var peak = 0
                for (i in session.count until session.count + read) {
                    val amplitude = abs(session.samples[i].toInt())
                    peak = maxOf(peak, amplitude)
                    if (diagnostics.enabled) {
                        session.squares += amplitude.toDouble() * amplitude
                        if (amplitude <= 256) session.silent++
                        if (amplitude >= 32767) session.clipped++
                    }
                }
                session.count += read
                session.level = peak / 32768.0
                if (diagnostics.enabled) {
                    session.chunks++
                    session.peak = maxOf(session.peak, peak)
                    val now = SystemClock.elapsedRealtime()
                    if (now >= session.nextLog) {
                        session.nextLog = now + 1000
                        diagnostics.event("Audio", "recording.progress", session.id, Log.DEBUG) { session.stats() }
                    }
                }
            }
        } catch (failure: Exception) {
            session.failed = !session.stopped
            diagnostics.event("Audio", "capture.failed", session.id, Log.ERROR, failure) {
                mapOf("reason" to "audio_record_read", "recoverable" to true)
            }
        } finally {
            stopRecorder(session)
            session.recorder.release()
            diagnostics.event("Audio", "recorder.disposed", session.id) { session.stats() +
                mapOf("capacity_reached" to (session.count == MAX_SAMPLES)) }
        }
    }

    private fun stopRecorder(session: Capture) {
        val error = session.stop()
        if (error != null) diagnostics.event("Audio", "recorder.stop_failed", session.id, Log.WARN, error) {
            mapOf("reason" to "audio_record_stop")
        }
    }

    private fun finishCapture(result: MethodChannel.Result, id: String?) {
        val session = capture
        if (session == null || id == null || session.id != id) {
            diagnostics.event("Audio", "stop.rejected", id, Log.WARN) { mapOf("reason" to "no_active_capture") }
            result.error("recording", null, null)
            return
        }
        capture = null
        stopRecorder(session)
        val request = Inference(result, session.id ?: id)
        processing = request
        captureWorker.execute {
            diagnostics.event("Audio", "recording.stopped", request.id) { session.stats() }
            main.post {
                if (request.cancelled || session.failed) {
                    session.samples.fill(0)
                    complete(request, if (request.cancelled) "cancelled" else "recording")
                } else {
                    infer(request, session.samples, session.count, if (diagnostics.enabled) session.stats() else null)
                }
            }
        }
    }

    private fun infer(request: Inference, pcm: ShortArray, count: Int, audio: Map<String, Any?>? = null) {
        diagnostics.event("STT", "recognition.requested", request.id) {
            mapOf("samples" to count, "sample_rate" to SAMPLE_RATE, "input_ms" to count * 1000L / SAMPLE_RATE,
                "mode" to "batch", "recognizer_confidence_available" to false)
        }
        if (count < MIN_SAMPLES) {
            pcm.fill(0)
            complete(request, "tooShort")
            return
        }
        inferenceWorker.execute {
            var code = "model"
            var detail: VoiceFailure? = null
            var value: Map<String, Any?>? = null
            try {
                if (!request.cancelled) {
                    val started = SystemClock.elapsedRealtime()
                    val engine = loadRecognizer(request.id)
                    val ready = SystemClock.elapsedRealtime()
                    if (!request.cancelled) {
                        code = "inference"
                        val samples = FloatArray(count) { pcm[it] / 32768f }
                        val inferenceStart = SystemClock.elapsedRealtime()
                        diagnostics.event("STT", "inference.started", request.id) {
                            mapOf("preprocess_ms" to (inferenceStart - ready).takeIf { diagnostics.performance })
                        }
                        val raw = try {
                            engine.transcribeWithoutStreaming(samples, SAMPLE_RATE)?.text()
                                ?: error("Missing native transcript")
                        } finally {
                            samples.fill(0f)
                        }
                        val text = raw.trim()
                        val inferenceEnd = SystemClock.elapsedRealtime()
                        val inferenceMs = inferenceEnd - inferenceStart
                        diagnostics.event("STT", if (text.isEmpty()) "recognition.empty" else "recognition.completed", request.id) {
                            mapOf("characters" to text.length, "recognizer_confidence_available" to false,
                                "inference_ms" to inferenceMs.takeIf { diagnostics.performance },
                                "real_time_factor" to (inferenceMs * SAMPLE_RATE / (count * 1000.0)).takeIf { diagnostics.performance })
                        }
                        value = mapOf(
                            "text" to text,
                            "rawText" to raw.takeIf { BuildConfig.DEBUG && (diagnostics.transcripts || diagnostics.rawTranscripts) },
                            "modelInitializationMs" to initializationMs.takeIf { diagnostics.performance },
                            "audio" to audio,
                            "preprocessMs" to (inferenceStart - ready).takeIf { diagnostics.performance },
                            "recognitionMs" to inferenceMs.takeIf { diagnostics.performance },
                            "initMs" to ready - started,
                            "inferenceMs" to SystemClock.elapsedRealtime() - ready,
                            "samples" to count,
                            "device" to android.os.Build.MODEL,
                            "api" to android.os.Build.VERSION.SDK_INT,
                            "abi" to android.os.Build.SUPPORTED_ABIS.firstOrNull(),
                        )
                    }
                }
            } catch (failure: Exception) {
                detail = voiceFailure(failure, if (code == "model") VoiceFailure.LOAD else VoiceFailure.INFERENCE)
                diagnostics.event(if (code == "model") "Model" else "STT", "recognition.failed",
                    request.id, Log.ERROR, failure) { mapOf("reason" to code) }
            } catch (failure: LinkageError) {
                code = "model"
                detail = VoiceFailure.LINKAGE
                diagnostics.event("Model", "native.linkage_failed", request.id, Log.ASSERT, failure)
            } finally {
                pcm.fill(0)
                diagnostics.event("Audio", "buffer.cleared", request.id, Log.DEBUG)
            }
            main.post { complete(request, code, value, detail) }
        }
    }

    private fun complete(request: Inference, code: String, value: Map<String, Any?>? = null,
        detail: VoiceFailure? = null) {
        processing = null
        if (request.cancelled) {
            diagnostics.event("STT", "result.discarded", request.id) { mapOf("reason" to "cancelled") }
        } else if (value == null) {
            diagnostics.event("STT", "result.failed", request.id, Log.WARN) { mapOf("reason" to code) }
        }
        when {
            request.cancelled -> request.result.error("cancelled", null, null)
            value == null -> request.result.error(code, detail?.message, detail?.details(request.id))
            else -> request.result.success(value)
        }
    }

    fun resume() {
        foreground = true
        diagnostics.event("Voice", "android.resumed", capture?.id ?: processing?.id, Log.DEBUG)
    }

    fun pause() {
        diagnostics.event("Voice", "android.paused", capture?.id ?: processing?.id, Log.DEBUG)
        foreground = false
        cancel("android_pause")
    }

    private fun cancel(reason: String, id: String? = null) {
        val activeId = capture?.id ?: processing?.id
        if (id != null && activeId != id) return
        if (activeId != null) diagnostics.event("Audio", "recording.cancelled", activeId) {
            mapOf("reason" to reason, "inference_pending" to (processing != null))
        }
        processing?.cancelled = true
        capture?.let { session ->
            stopRecorder(session)
            captureWorker.execute {
                session.samples.fill(0)
                diagnostics.event("Audio", "buffer.cleared", session.id, Log.DEBUG)
            }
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
                    runCatching { recognizer?.close() }.onFailure {
                        diagnostics.event("Model", "recognizer.dispose_failed", priority = Log.ERROR, error = it)
                    }
                    recognizer = null
                    diagnostics.event("Model", "recognizer.disposed")
                }
                inferenceWorker.shutdown()
            }
        }
        captureWorker.shutdown()
    }

    private fun loadRecognizer(id: String?): Transcriber {
        recognizer?.let {
            diagnostics.event("Model", "recognizer.reused", id, Log.DEBUG)
            return it
        }
        diagnostics.event("Model", "preparation.started", id) {
            mapOf("model" to "Moonshine Tiny Streaming Arabic", "revision" to "quantized_26_08_24",
                "asset_directory" to MODEL, "format" to "quantized ORT", "runtime" to RUNTIME,
                "sample_rate" to SAMPLE_RATE, "mode" to "batch", "inference_worker_threads" to 1,
                "ort_thread_count" to "runtime_default_unreported")
        }
        val root = File(context.noBackupFilesDir, MODEL)
        val staging = File(context.noBackupFilesDir, "$MODEL.tmp")
        fun openAsset(name: String): InputStream = try {
            context.assets.open("$MODEL/$name")
        } catch (failure: java.io.IOException) {
            throw VoiceStageException(VoiceFailure.ASSET_MISSING, failure)
        }
        val entries = try {
            openAsset("SHA256SUMS").bufferedReader().useLines { lines ->
                lines.associate {
                    val (sha, name) = it.trim().split(Regex("\\s+"), limit = 2)
                    require(sha.matches(Regex("[0-9a-f]{64}")) && name in ASSET_BYTES)
                    name to sha
                }.also { require(it.keys == ASSET_BYTES.keys) }
            }
        } catch (failure: VoiceStageException) {
            throw failure
        } catch (failure: Exception) {
            throw VoiceStageException(VoiceFailure.CONFIG_INVALID, failure)
        }
        fun valid(directory: File, phase: String): Boolean {
            var allValid = true
            for ((name, digest) in entries) {
                val file = File(directory, name)
                val exists = file.isFile
                val matched = exists && file.inputStream().use(::sha256) == digest
                diagnostics.event("Model", "asset.verified", id, if (matched) Log.DEBUG else Log.WARN) {
                    mapOf("name" to name, "phase" to phase, "exists" to exists,
                        "expected_bytes" to ASSET_BYTES[name], "actual_bytes" to file.length().takeIf { exists },
                        "checksum_matches" to matched)
                }
                if (!matched) {
                    allValid = false
                    break
                }
            }
            return allValid
        }
        if (!valid(root, "existing")) {
            val extractionStarted = SystemClock.elapsedRealtime()
            diagnostics.event("Model", "extraction.started", id) {
                mapOf("expected_files" to org.json.JSONArray(entries.keys), "reason" to "missing_or_checksum_mismatch")
            }
            staging.deleteRecursively()
            if (context.noBackupFilesDir.usableSpace < ASSET_BYTES.values.sum() || !staging.mkdirs()) {
                throw VoiceStageException(VoiceFailure.STORAGE)
            }
            try {
                for (name in entries.keys) {
                    try {
                        openAsset(name).use { source ->
                            File(staging, name).outputStream().use { source.copyTo(it) }
                        }
                    } catch (error: Exception) {
                        diagnostics.event("Model", "asset.extraction_failed", id, Log.ERROR, error) {
                            mapOf("name" to name, "reason" to "bundled_asset_read_or_private_write_failed")
                        }
                        if (error is VoiceStageException) throw error
                        throw VoiceStageException(VoiceFailure.STORAGE, error)
                    }
                }
                if (!valid(staging, "extracted")) throw VoiceStageException(VoiceFailure.CHECKSUM)
                if (!root.deleteRecursively() || !staging.renameTo(root)) {
                    throw VoiceStageException(VoiceFailure.STORAGE)
                }
                diagnostics.event("Model", "extraction.completed", id) {
                    mapOf("duration_ms" to (SystemClock.elapsedRealtime() - extractionStarted).takeIf { diagnostics.performance })
                }
            } finally {
                staging.deleteRecursively()
            }
        } else {
            diagnostics.event("Model", "extraction.reused", id)
        }
        val loadStarted = SystemClock.elapsedRealtime()
        diagnostics.event("Model", "initialization.started", id)
        val engine = Transcriber()
        try {
            engine.loadFromFiles(root.absolutePath, JNI.MOONSHINE_MODEL_ARCH_TINY_STREAMING)
            check(engine.isLoaded)
        } catch (failure: Exception) {
            runCatching { engine.close() }
            throw VoiceStageException(VoiceFailure.LOAD, failure)
        }
        initializationMs = SystemClock.elapsedRealtime() - loadStarted
        recognizer = engine
        diagnostics.event("Model", "initialization.completed", id) {
            mapOf("duration_ms" to initializationMs.takeIf { diagnostics.performance })
        }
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
        private val SESSION_ID = Regex("[a-zA-Z0-9_.-]{1,60}")
        private const val MODEL = "moonshine-ar-v1"
        private const val RUNTIME = "ai.moonshine:moonshine-voice:0.1.6"
        private val ASSET_BYTES = mapOf("adapter.ort" to 1318472, "cross_kv.ort" to 1288120,
            "decoder_kv.ort" to 19717336, "encoder.ort" to 7772792, "frontend.model.ort" to 23176,
            "frontend.weights.ort" to 2093280, "streaming_config.json" to 509, "tokenizer.bin" to 135726)
        private const val SAMPLE_RATE = 16_000
        private const val MIN_SAMPLES = SAMPLE_RATE / 2
        private const val MAX_SAMPLES = 30 * SAMPLE_RATE
    }
}
