package nl.jknaapen.fladder.player

import androidx.media3.common.C
import androidx.media3.common.ColorInfo
import androidx.media3.common.Format
import androidx.media3.common.MimeTypes
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class TvPlaybackOutputTest {
    @Test
    fun usesTheDecodedStreamsFormatForBadgesAndDetails() {
        val received = Format.Builder()
            .setSampleMimeType(MimeTypes.VIDEO_H264)
            .setWidth(3840)
            .setHeight(1632)
            .setFrameRate(23.976f)
            .setAverageBitrate(9_123_000)
            .setColorInfo(ColorInfo.Builder().setColorTransfer(C.COLOR_TRANSFER_SDR).build())
            .build()

        assertEquals("H.264 · 3840×1632 · SDR", tvVideoFormatLabel(received))
        assertEquals("H.264 · 3840×1632 · SDR · 23.98 fps", tvVideoFormatLabel(received, detailed = true))
        assertEquals("9.12 Mbps", tvVideoBitrateLabel(received.averageBitrate.toLong()))
    }

    @Test
    fun incompleteFormatDoesNotInheritSourceMetadataOrReportUnknownAsSdr() {
        assertNull(tvVideoFormatLabel(Format.Builder().build()))
        val received = Format.Builder()
            .setSampleMimeType(MimeTypes.VIDEO_AV1)
            .setWidth(1920)
            .setPeakBitrate(4_000_000)
            .build()

        assertEquals("AV1", tvVideoFormatLabel(received, detailed = true))
        assertNull(tvVideoBitrateLabel(received.averageBitrate.toLong()))
        assertEquals("4.00 Mbps", tvVideoPeakBitrate(received))
    }

    @Test
    fun distinguishesDolbyVisionPqAndHlg() {
        fun label(mimeType: String, colorTransfer: Int) = tvVideoFormatLabel(
            Format.Builder().setSampleMimeType(mimeType)
                .setColorInfo(ColorInfo.Builder().setColorTransfer(colorTransfer).build()).build()
        )

        assertEquals("H.265 · HDR (PQ)", label(MimeTypes.VIDEO_H265, C.COLOR_TRANSFER_ST2084))
        assertEquals("H.265 · HLG", label(MimeTypes.VIDEO_H265, C.COLOR_TRANSFER_HLG))
        assertEquals("Dolby Vision", label(MimeTypes.VIDEO_DOLBY_VISION, C.COLOR_TRANSFER_ST2084))
    }
}
