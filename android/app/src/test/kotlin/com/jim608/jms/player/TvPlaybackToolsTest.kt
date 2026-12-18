package com.jim608.jms.player

import com.jim608.jms.composables.dialogs.sceneRows
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Test

class TvPlaybackToolsTest {
    @Test
    fun dialogueRowsRespectTimingSectionsAndPreserveCommas() {
        val source = """
            [Script Info]
            Dialogue: 0:00:00.00,0:00:02.00,ignore
            [Events]
            Format: Start, End, Text
            Comment: 0:00:00.00,0:00:03.00,comment
            Dialogue: 0:00:00.01,0:00:03.123,{\an8}First,\Nsecond{\i1}
            Dialogue: 0:00:00.01,0:00:03.123,First,\Nsecond
            Dialogue: 0:00:01.00,0:00:03.00,{\p1}m 0 0{\p0}
            Dialogue: 0:00:01.00,0:00:00.00,bad
            Dialogue: 1:02:03.4,1:02:04.00,甲\h乙
            [Fonts]
            Dialogue: 1:02:03.4,1:02:04.00,ignored
        """.trimIndent()
        val expected = listOf(
            TvTimedCue(10_000L, 3_123_000L, listOf("First, second")),
            TvTimedCue(3_723_400_000L, 3_724_000_000L, listOf("甲 乙")),
        )
        assertEquals(expected, assDialogues(source.toByteArray()))
        assertEquals(expected, assDialogues(source.toByteArray(Charsets.UTF_16)))
        assertThrows(IllegalStateException::class.java) { assDialogues(source.toByteArray()) { error("cancel") } }
    }

    @Test
    fun defaultSsaAndReorderedColumns() {
        val source = """
            [Events]
            Dialogue: Marked=0,0:00:05.80,0:00:06.12,Default,,0,0,0,,Hi
            Format: Marked,End,Start,Text
            Dialogue: Marked=0,0:00:09.92,0:00:08.01,Hello
            Format: End,Start,Style
            Dialogue: 0:00:11.01,0:00:09.01,broken
        """.trimIndent()
        assertEquals(listOf(5800_000L, 8010_000L), assDialogues(source.toByteArray()).map { it.startUs })
    }

    @Test
    fun driftCorrectsBothAnchorsAndReverseSeekAndClearsOnManualEditOrSwitch() {
        val a = TvTimingPoint(10_000, 11_000)
        val b = TvTimingPoint(110_000, 109_000)
        val curve = requireNotNull(TvTimingCurve.between(a, b))
        assertEquals(-1000L, curve.offsetAt(a.videoMs))
        assertEquals(1000L, curve.offsetAt(b.videoMs))
        assertEquals(0L, curve.offsetAt(60_000))
        assertEquals(60_000L, curve.offsetAt(100_000_000))
        assertEquals(500L, TvTimingCurve.between(b, a)?.offsetAt(85_000))
        val state = TvSubtitleOffsetState(TvSubtitleSelection("id", 2), curve = curve)
        assertTrue(state.shifted)
        assertNull(state.adjust(0).curve)
        assertNull(state.select(null).curve)
        assertNull(state.select(TvSubtitleSelection("id", 3)).curve)
    }

    @Test
    fun invalidCalibrationIsRejected() {
        val start = TvTimingPoint(1000, 1000)
        assertNull(TvTimingCurve.between(start, TvTimingPoint(30_999, 31_000)))
        assertNull(TvTimingCurve.between(start, TvTimingPoint(40_000, 10_000)))
        assertNull(TvTimingCurve.between(start, TvTimingPoint(9_000_000, 8_930_000)))
        assertNull(TvTimingCurve.between(start, TvTimingPoint(-1, 8000)))
    }

    @Test
    fun topBottomToggleKeepsSideLightAndSkipsLetterboxCaptureWhenOff() {
        val side = AmbientBounds(12, 0, 88, 100)
        val horizontal = AmbientBounds(0, 12, 100, 88)
        val full = AmbientBounds(0, 0, 100, 100)
        assertTrue(ambientCaptureNeeded(100, 100, side, false))
        assertFalse(ambientCaptureNeeded(100, 100, horizontal, false))
        assertTrue(ambientCaptureNeeded(100, 100, horizontal, true))
        assertFalse(ambientCaptureNeeded(100, 100, full, false))
        assertTrue(ambientCaptureNeeded(100, 100, full, true))
        assertFalse(ambientCaptureNeeded(100, 100, AmbientBounds(0, 100, 100, 200), true))
    }

    @Test
    fun mixedLayoutAndEncodedBlackBarsKeepSideColorAndExtentWhenHorizontalGlowIsOff() {
        val raw = AmbientBounds(240, 60, 1680, 1020)
        val pixels = IntArray(16 * 24) { i ->
            when {
                i / 16 !in 3..20 -> 0
                i % 16 < 8 -> 0x2266cc
                else -> 0xcc4422
            }
        }
        val (colors, rows) = sampleAmbientPicture(pixels, 16, 24)
        assertEquals(3, rows)
        val tracker = EncodedBarTracker()
        repeat(2) { tracker.observe(rows, 24) }
        val on = ambientGeometry(raw, tracker.fraction, true)
        val off = ambientGeometry(raw, tracker.fraction, false)
        assertTrue(ambientCaptureNeeded(1920, 1080, raw, false))
        assertEquals(AmbientBounds(240, 180, 1680, 900), on.picture)
        assertEquals(on.picture, off.picture)
        assertTrue(on.paintHorizontal && on.paintEncoded)
        assertFalse(off.paintHorizontal)
        assertFalse(off.paintEncoded)
        for (i in 0 until AMBIENT_EDGE_SEGMENTS) {
            assertEquals(0x2266cc, colors[AmbientEdge.LEFT.ordinal * AMBIENT_EDGE_SEGMENTS + i])
            assertEquals(0xcc4422, colors[AmbientEdge.RIGHT.ordinal * AMBIENT_EDGE_SEGMENTS + i])
        }
    }

    @Test
    fun media3OverlaySitsAboveSurfaceAndBelowCaptionsAndIsSkippedWhenUnavailable() {
        // exo_content_frame contains SurfaceView, shutter, image, artwork, subtitle and progress.
        assertEquals(1, encodedLayerIndex(0, 4))
        assertEquals(1, encodedLayerIndex(0, 1))
        assertEquals(1, encodedLayerIndex(0, -1))
        assertNull(encodedLayerIndex(3, 2))
        assertNull(encodedLayerIndex(-1, 3))
        val full = AmbientBounds(0, 0, 1920, 1080)
        assertFalse(ambientGeometry(full, 0f, true).paintEncoded)
        assertTrue(ambientGeometry(full, 0.1f, true).paintEncoded)
        assertFalse(ambientGeometry(full, 0.1f, false).paintEncoded)
    }

    @Test
    fun encodedMatteRequiresTwoSuccessiveMatchesAndDisappearsImmediately() {
        val pixels = IntArray(16 * 24) { if (it / 16 in 3..20) 0x666666 else 0 }
        assertEquals(3, encodedBarRows(pixels, 16, 24))
        pixels[0] = 255
        assertEquals(0, encodedBarRows(pixels, 16, 24))
        assertEquals(0, encodedBarRows(IntArray(16 * 24), 16, 24))
        val bars = EncodedBarTracker()
        bars.observe(3, 24)
        assertEquals(0f, bars.fraction, 0f)
        bars.observe(3, 24)
        assertEquals(0.125f, bars.fraction, 0f)
        bars.observe(0, 24)
        assertEquals(0f, bars.fraction, 0f)
        bars.observe(0, 24)
        assertTrue(bars.probeDelay(false) > 1_000L)
        assertEquals(0L, bars.probeDelay(true))
        bars.reset()
        assertEquals(0L, bars.probeDelay(false))
    }

    @Test
    fun comparisonPlanRequiresCompleteWindowAndOnlyTogglesAvailableFeatures() {
        assertNull(comparisonPlan(7999, 60_000, true, true))
        assertNull(comparisonPlan(12_000, 12_500, true, true))
        assertNull(comparisonPlan(12_000, 24_000, false, false))
        val plan = requireNotNull(comparisonPlan(12_000, 24_000, true, true))
        assertEquals(4000L, plan.startMs)
        assertEquals(12_000L, plan.endMs)
        assertEquals(TvPass.entries.toList(), plan.passes)
        assertEquals(listOf(TvPass.CURRENT, TvPass.WITHOUT_CAPTIONS),
            comparisonPlan(12_000, 24_000, false, true)?.passes)
    }

    @Test
    fun comparisonDoesNotInterpretStallsOrNoiseAsSubtitleLag() {
        val current = TvPassResult(TvPass.CURRENT, 6, 0)
        val alternate = TvPassResult(TvPass.WITHOUT_CAPTIONS, 2, 0)
        assertEquals(TvPass.WITHOUT_CAPTIONS, lowerDropPass(listOf(current, alternate)))
        assertNull(lowerDropPass(listOf(current, alternate.copy(bufferingMs = 200))))
        assertNull(lowerDropPass(listOf(current, alternate.copy(drops = 5))))
        assertNull(lowerDropPass(emptyList()))
    }

    @Test
    fun decoderHintRequiresBothRecognizedSoftwareAndRecentDrops() {
        assertTrue(softwareVideoHint("c2.android.av1.decoder", TvPlaybackHint.DROPS))
        assertFalse(softwareVideoHint("c2.android.av1.decoder", TvPlaybackHint.NETWORK))
        assertFalse(softwareVideoHint("c2.vendor.av1.decoder", TvPlaybackHint.DROPS))
        assertFalse(softwareVideoHint(null, TvPlaybackHint.DROPS))
    }

    @Test
    fun profileRejectsUnknownDimensionsAndCannotOverridePriority() {
        assertNull(deviceClass("video/avc", -1, false))
        assertEquals("av1-uhd-regular", deviceClass("video/av01", 2160, false))
        assertEquals("avc-hd-ass", deviceClass("video/avc", 1080, true))
        assertEquals("other-hd-regular", deviceClass("custom", 1080, false))
        val work = TvAmbientWork.NORMAL
        assertEquals(TvAmbientWork.REDUCED, adaptedAmbient(work, true, false, null))
        assertEquals(TvAmbientWork.SUSPENDED, adaptedAmbient(work, true, true, null))
        assertEquals(TvAmbientWork.SUSPENDED, adaptedAmbient(work, true, false, TvPass.WITHOUT_LIGHT))
        assertEquals(work, adaptedAmbient(work, false, false, TvPass.WITHOUT_CAPTIONS))
    }

    @Test
    fun scenesHaveBoundedNotesSortedPositionsAndNoDuplicates() {
        val rows = listOf(null, mapOf("ms" to -1), mapOf("ms" to 1000), mapOf("ms" to 50),
            mapOf("ms" to 50), mapOf("ms" to 1L, "note" to "Z".repeat(140)))
        val valid = requireNotNull(sceneRows(rows, 1000))
        assertEquals(listOf(1L, 50L), valid.map { it.ms })
        assertEquals(120, valid.first().note.length)
        assertNull(sceneRows("error", 1000))
        assertEquals(100, sceneRows((1..110).map { mapOf("ms" to it) }, 1000)?.size)
    }
}
