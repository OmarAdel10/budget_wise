package com.example.budget_wise

import android.util.Log
import org.json.JSONObject
import java.time.Instant
import java.time.temporal.ChronoUnit

internal class VoiceLog {
    @Volatile var enabled = false
    @Volatile var performance = false
    @Volatile var transcripts = false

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
                row.put("error_type", error.javaClass.simpleName)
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
