package nl.jknaapen.fladder.player

import androidx.compose.runtime.compositionLocalOf
import androidx.media3.common.C
import androidx.media3.common.Format
import androidx.media3.common.MimeTypes
import java.util.Locale

internal data class TvPlaybackOutput(val format: Format? = null, val decoderName: String? = null)

internal val LocalTvPlaybackOutput = compositionLocalOf<TvPlaybackOutput?> { null }

internal fun tvVideoFormatLabel(format: Format, detailed: Boolean = false): String? {
    val codec = when (format.sampleMimeType) {
        MimeTypes.VIDEO_H264 -> "H.264"
        MimeTypes.VIDEO_H265 -> "H.265"
        MimeTypes.VIDEO_AV1 -> "AV1"
        MimeTypes.VIDEO_VP8 -> "VP8"
        MimeTypes.VIDEO_VP9 -> "VP9"
        MimeTypes.VIDEO_MPEG2 -> "MPEG-2"
        else -> format.sampleMimeType?.takeUnless { it == MimeTypes.VIDEO_DOLBY_VISION }
    }
    val resolution = if (format.width > 0 && format.height > 0) "${format.width}×${format.height}" else null
    val dynamicRange = if (format.sampleMimeType == MimeTypes.VIDEO_DOLBY_VISION) {
        "Dolby Vision"
    } else {
        when (format.colorInfo?.colorTransfer) {
            C.COLOR_TRANSFER_SDR, C.COLOR_TRANSFER_SRGB -> "SDR"
            C.COLOR_TRANSFER_ST2084 -> "HDR (PQ)"
            C.COLOR_TRANSFER_HLG -> "HLG"
            else -> null
        }
    }
    val frameRate = format.frameRate.takeIf { detailed && it.isFinite() && it > 0 }
        ?.let { String.format(Locale.ROOT, "%.2f fps", it) }
    return listOfNotNull(codec, resolution, dynamicRange, frameRate).joinToString(" · ").ifEmpty { null }
}

internal fun tvVideoPeakBitrate(format: Format): String? = tvVideoBitrateLabel(format.peakBitrate.toLong())

internal fun tvVideoBitrateLabel(bitsPerSecond: Long?): String? = bitsPerSecond?.takeIf { it > 0 }
    ?.let { String.format(Locale.ROOT, "%.2f Mbps", it / 1_000_000.0) }
