package com.example.budget_wise

import android.util.Log
import org.json.JSONObject
import java.time.Instant
import java.time.temporal.ChronoUnit

internal enum class VoiceFailure(val code: String, val checkpoint: String, val message: String,
    val recoverable: Boolean = true, val action: String = "retry_recording") {
    AUDIO_INIT("audio_init", "capture", "Android could not initialize or start AudioRecord."),
    ASSET_MISSING("asset_missing", "model", "A required bundled model asset could not be opened.", false, "rebuild_apk"),
    CONFIG_INVALID("configuration_invalid", "model", "The bundled model configuration is invalid.", false, "rebuild_apk"),
    CHECKSUM("checksum_mismatch", "model", "An extracted model asset did not match its checksum.", false, "rebuild_apk"),
    STORAGE("storage_unavailable", "model", "Private model storage is unavailable or has insufficient space.", true, "check_device_storage"),
    LINKAGE("runtime_linkage", "model", "The Moonshine native library could not be linked.", false, "check_apk_abi"),
    LOAD("runtime_initialization", "model", "The Moonshine runtime could not initialize the verified model.", false, "check_runtime_and_model"),
    INFERENCE("native_inference", "inference", "Moonshine could not decode PCM or returned no transcript.");

    fun details(session: String?) = mapOf(
        "native_code" to code, "checkpoint" to checkpoint, "session" to session,
        "recoverable" to recoverable, "recovery_action" to action, "error_message" to message,
    )
}

internal class VoiceStageException(val failure: VoiceFailure, cause: Throwable? = null) :
    IllegalStateException(failure.message, cause)

internal fun voiceFailure(error: Throwable, fallback: VoiceFailure): VoiceFailure = when (error) {
    is VoiceStageException -> error.failure
    is LinkageError -> VoiceFailure.LINKAGE
    else -> fallback
}

internal class VoiceLog {
    @Volatile var enabled = false
    @Volatile var performance = false
    @Volatile var transcripts = false
    @Volatile var rawTranscripts = false

    fun event(
        component: String,
        event: String,
        session: String? = null,
        priority: Int = Log.INFO,
        error: Throwable? = null,
        fields: () -> Map<String, Any?> = { emptyMap() },
    ) {
        if (!BuildConfig.DEBUG || !enabled) return
        runCatching {
            val row = JSONObject()
                .put("timestamp", Instant.now().truncatedTo(ChronoUnit.MILLIS).toString())
                .put("severity", when (priority) {
                    Log.VERBOSE -> "TRACE"
                    Log.DEBUG -> "DEBUG"
                    Log.WARN -> "WARNING"
                    Log.ERROR -> "ERROR"
                    Log.ASSERT -> "CRITICAL"
                    else -> "INFO"
                })
                .put("component", component)
                .put("event", event)
                .put("session", session ?: "startup")
            fields().forEach { (key, value) -> row.put(key, value ?: JSONObject.NULL) }
            if (error != null) {
                row.put("error_type", (error.cause ?: error).javaClass.simpleName)
                val safe = when (component) {
                    "Audio" -> voiceFailure(error, VoiceFailure.AUDIO_INIT)
                    "Model" -> voiceFailure(error, VoiceFailure.LOAD)
                    "STT" -> voiceFailure(error, VoiceFailure.INFERENCE)
                    else -> null
                }
                safe?.details(session)?.forEach { (key, value) -> row.put(key, value ?: JSONObject.NULL) }
                row.put("stack", org.json.JSONArray(error.stackTrace.take(8).map {
                    "${it.className}.${it.methodName}:${it.lineNumber}"
                }))
            }
            Log.println(priority, "BW.$component", row.toString())
        }
    }

    fun forward(lines: List<*>?) {
        if (!BuildConfig.DEBUG || !enabled) return
        for (entry in lines.orEmpty().take(128)) {
            val row = entry as? Map<*, *> ?: continue
            val tag = row["tag"] as? String ?: continue
            val line = row["line"] as? String ?: continue
            val level = row["level"] as? Int ?: continue
            if (tag !in TAGS || line.length > 3600) continue
            Log.println(when {
                level >= 1200 -> Log.ASSERT
                level >= 1000 -> Log.ERROR
                level >= 900 -> Log.WARN
                level >= 800 -> Log.INFO
                level >= 500 -> Log.DEBUG
                else -> Log.VERBOSE
            }, tag, line)
        }
    }

    companion object {
        private val TAGS = listOf("Voice", "Audio", "Model", "STT", "Parser", "Resolver",
            "Draft", "Persistence", "Recovery", "Benchmark", "Performance").map { "BW.$it" }.toSet()
    }
}
