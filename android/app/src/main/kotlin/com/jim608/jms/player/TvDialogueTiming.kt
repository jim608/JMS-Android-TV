package com.jim608.jms.player

import java.io.IOException
import kotlin.math.abs
import kotlin.math.roundToLong

internal data class TvTimingPoint(val videoMs: Long, val lineMs: Long) {
    val offset get() = videoMs - lineMs
}

/** Position-based correction. Never write a variable per-file delay as a series preference. */
internal class TvTimingCurve private constructor(private val start: TvTimingPoint, private val rate: Double) {
    fun offsetAt(ms: Long): Long =
        (start.offset + (ms - start.videoMs) * rate).roundToLong().coerceIn(-60_000L, 60_000L)

    companion object {
        fun between(first: TvTimingPoint, second: TvTimingPoint): TvTimingCurve? {
            val distance = second.videoMs - first.videoMs
            if (first.videoMs < 0 || first.lineMs < 0 || second.videoMs < 0 || second.lineMs < 0 ||
                first.offset !in -60_000L..60_000L || second.offset !in -60_000L..60_000L ||
                abs(distance) < 30_000L) return null
            val rate = (second.offset - first.offset).toDouble() / distance
            return if (abs(rate) <= 0.08) TvTimingCurve(first, rate) else null
        }
    }
}

private val assTime = Regex("""(\d{1,3}):([0-5]\d):([0-5]\d)[.:](\d{1,3})""")
private val drawing = Regex("""\\p[1-9]""", RegexOption.IGNORE_CASE)
private val controlBlock = Regex("""\{[^{}]*}""")

private fun parseTime(value: String): Long? {
    val (h, m, s, f) = assTime.matchEntire(value.trim())?.destructured ?: return null
    return ((h.toLong() * 60 + m.toLong()) * 60 + s.toLong()) * 1000 + f.padEnd(3, '0').toLong()
}

/** Dialogue picker only. libass still renders the original track, including positioning and effects. */
internal fun assDialogues(bytes: ByteArray, check: () -> Unit = {}): List<TvTimedCue<String>> {
    val charset = if (bytes.size >= 2 &&
        ((bytes[0] == 0xff.toByte() && bytes[1] == 0xfe.toByte()) ||
         (bytes[0] == 0xfe.toByte() && bytes[1] == 0xff.toByte()))) Charsets.UTF_16 else Charsets.UTF_8
    val result = mutableListOf<TvTimedCue<String>>()
    val seen = hashSetOf<Pair<Long, String>>()
    var events = false
    var fields = 10
    var start = 1
    var end = 2
    for (raw in bytes.toString(charset).removePrefix("\uFEFF").lineSequence()) {
        check()
        if (raw.length > 4096) continue
        val line = raw.trim()
        when {
            line.startsWith("[") -> events = line.equals("[Events]", ignoreCase = true)
            !events -> continue
            line.startsWith("Format:", true) -> {
                val keys = line.substringAfter(':').split(',').map { it.trim().lowercase() }
                fields = if (keys.last() == "text" && keys.size in 3..32) keys.size else 0
                start = keys.indexOf("start")
                end = keys.indexOf("end")
            }
            line.startsWith("Dialogue:", true) && fields > 0 && start >= 0 && end >= 0 -> {
                val parts = line.substringAfter(':').split(',', limit = fields)
                if (parts.size != fields) continue
                val beginMs = parseTime(parts[start]) ?: continue
                val endMs = parseTime(parts[end]) ?: continue
                val content = parts.last()
                if (endMs <= beginMs || drawing.containsMatchIn(content)) continue
                val text = content.replace(controlBlock, "").replace("\\N", " ", true)
                    .replace("\\h", " ").trim().take(180)
                if (text.isBlank() || !seen.add(beginMs to text)) continue
                if (result.size >= 25_000) throw IOException("Subtitle timing cue limit exceeded")
                result.add(TvTimedCue(beginMs * 1000, endMs * 1000, listOf(text)))
            }
        }
    }
    return result
}
