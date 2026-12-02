package nl.jknaapen.fladder.utility

import SubtitleTrack
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class SubtitleTrackMappingTest {
    private val off = SubtitleTrack("Off", "", "", -1, false)
    private val ass = SubtitleTrack("中文", "zh", "ass", 7, true, "https://example.invalid/Stream.ass")
    private val srt = SubtitleTrack("中文", "zh", "srt", 4, true, "https://example.invalid/Stream.srt")
    private val embedded = SubtitleTrack("中文", "zh", "pgs", 9, false)

    private fun group(number: Int, formatId: String) = InternalTrack(2, number, 0, "中文", formatId)

    @Test
    fun standaloneAssHasAnIdForLibassAndCanBeSelectedOrDisabled() {
        val sidecar = group(0, ass.externalFormatId)
        val subtitles = listOf(off, ass)
        assertEquals("jms-subtitle-7", ass.externalFormatId)
        assertEquals(sidecar, listOf(sidecar).findSubtitleTrack(subtitles, ass.index))
        assertNull(listOf(sidecar).findSubtitleTrack(subtitles, off.index))
    }

    @Test
    fun serverBurnedTrackNeverMatchesALocalTextGroupOrChangesItsEmbeddedOrdinal() {
        val burned = ass.copy(external = false, url = null, serverRendered = true)
        val subtitles = listOf(off, burned, embedded)
        val container = group(0, "0:3")
        assertNull(listOf(container).findSubtitleTrack(subtitles, burned.index))
        assertEquals(container, listOf(container).findSubtitleTrack(subtitles, embedded.index))
    }

    @Test
    fun switchingTracksUsesTheirStreamIdsEvenWhenTheMergedGroupsHaveIdenticalLabelsInADifferentOrder() {
        val subRipGroup = group(0, "1:${srt.externalFormatId}")
        val embeddedGroup = group(1, "0:3")
        val assGroup = group(2, "2:${ass.externalFormatId}")
        val groups = listOf(subRipGroup, embeddedGroup, assGroup)
        val subtitles = listOf(off, ass, srt, embedded)
        assertEquals(assGroup, groups.findSubtitleTrack(subtitles, ass.index))
        assertEquals(subRipGroup, groups.findSubtitleTrack(subtitles, srt.index))
        assertEquals(embeddedGroup, groups.findSubtitleTrack(subtitles, embedded.index))
        assertNull(groups.findSubtitleTrack(subtitles, off.index))
        assertNull(groups.dropLast(1).findSubtitleTrack(subtitles, ass.index))
    }
}
