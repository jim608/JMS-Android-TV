package nl.jknaapen.fladder.player

import androidx.annotation.OptIn
import androidx.media3.common.Format
import androidx.media3.common.MimeTypes
import androidx.media3.common.util.UnstableApi
import io.github.peerless2012.ass.media.AssHandler
import io.github.peerless2012.ass.media.type.AssRenderType
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

@OptIn(UnstableApi::class)
class TvAssSubtitleOverlayTest {
    @Test
    fun capsTheAssCanvasProportionallyAndKeepsSmallFrames() {
        val handler = AssHandler(AssRenderType.OVERLAY_CANVAS, tvAssRenderConfig)
        val uhd = handler.computeRenderSize(3840, 2160)
        assertEquals(1920, uhd.width)
        assertEquals(1080, uhd.height)
        val small = handler.computeRenderSize(640, 360)
        assertEquals(640, small.width)
        assertEquals(360, small.height)
    }

    @Test
    fun runsOnlyForTheSelectedAssTrack() {
        val parsedAss = Format.Builder().setId("ass")
            .setSampleMimeType(MimeTypes.APPLICATION_MEDIA3_CUES).setCodecs(MimeTypes.TEXT_SSA).build()
        val rawAss = Format.Builder().setId("raw-ass").setSampleMimeType(MimeTypes.TEXT_SSA).build()
        val srt = Format.Builder().setId("srt").setSampleMimeType(MimeTypes.APPLICATION_SUBRIP).build()
        assertFalse(parsedAss.isSelectedAssTrack(false))
        assertFalse(srt.isSelectedAssTrack(true))
        assertTrue(parsedAss.isSelectedAssTrack(true))
        assertTrue(rawAss.isSelectedAssTrack(true))
    }
}
