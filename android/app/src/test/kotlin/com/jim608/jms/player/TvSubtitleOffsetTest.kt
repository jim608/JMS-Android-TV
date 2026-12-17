package com.jim608.jms.player

import java.io.ByteArrayInputStream
import java.io.IOException
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertThrows
import org.junit.Test

class TvSubtitleOffsetTest {
    @Test
    fun previousCurrentNextLinesRespectOffsetAndAbsoluteLimit() {
        val timeline = TvSubtitleTimeline(
            listOf(1L, 65L, 70L, 75L, 80L, 150L).map {
                TvTimedCue(it * 1_000_000, (it + 1) * 1_000_000, listOf(it))
            }
        )
        val choices = timeline.nearby(76_000, 5_000)
        assertEquals(listOf(65L, 70L, 75L), choices.flatMap { it.value })
        assertEquals(6_000L, 76_000 - choices[1].startUs / 1000)
        assertEquals(emptyList<Long>(), timeline.nearby(250_000, 0).flatMap { it.value })
    }

    @Test
    fun positiveDelayAndNegativeAdvanceMoveBothBoundariesAndHandleBackwardSeek() {
        val timeline = TvSubtitleTimeline(
            listOf(
                TvTimedCue(0, 1_000_000, listOf("序幕")),
                TvTimedCue(750_000, 1_200_000, listOf("overlap")),
            )
        )
        fun at(positionMs: Long, offsetMs: Long) = timeline.at(adjustedSubtitleTime(positionMs, offsetMs) * 1000)

        assertEquals(emptyList<String>(), at(99, 100))
        assertEquals(listOf("序幕"), at(100, 100))
        assertEquals(listOf("序幕", "overlap"), at(650, -100))
        assertEquals(listOf("overlap"), at(900, -100))
        assertEquals(emptyList<String>(), at(1100, -100))
        assertEquals(listOf("序幕"), at(100, 0))
    }

    @Test
    fun timingResetsOnAnotherSubtitleEpisodeOrOff() {
        val first = TvSubtitleSelection("first", 1)
        val state = TvSubtitleOffsetState().select(first).adjust(-100)
        assertEquals(-100L, state.assOffsetMs)
        assertEquals(state, state.select(first))
        assertEquals(0L, state.adjust(0).offsetMs)
        assertEquals(0L, state.select(first.copy(index = 2)).offsetMs)
        assertEquals(0L, state.select(first.copy(mediaId = "next")).offsetMs)
        assertNull(state.select(null).adjust(500).selection)
        assertEquals(0L, state.select(null).adjust(500).offsetMs)
        assertEquals(60_000L, state.adjust(Long.MAX_VALUE).offsetMs)
    }

    @Test
    fun boundedReaderPreservesUtf8AndStopsOversizedOrCanceledReads() {
        val srt = "1\n00:00:00,000 --> 00:00:01,000\n測試字幕\n".toByteArray(Charsets.UTF_8)
        assertArrayEquals(srt, readBoundedTvSubtitle(ByteArrayInputStream(srt), srt.size))
        assertThrows(IOException::class.java) {
            readBoundedTvSubtitle(ByteArrayInputStream(srt), srt.size - 1)
        }
        assertThrows(IllegalStateException::class.java) {
            readBoundedTvSubtitle(ByteArrayInputStream(srt)) { error("read cancelled") }
        }
    }
}
