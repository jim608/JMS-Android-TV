package com.jim608.jms.player

import PlaybackType
import android.content.Context
import android.os.SystemClock
import androidx.annotation.OptIn
import androidx.compose.runtime.compositionLocalOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.media3.common.C
import androidx.media3.common.Player
import androidx.media3.common.util.UnstableApi
import androidx.media3.exoplayer.ExoPlayer
import com.jim608.jms.objects.VideoPlayerObject
import kotlinx.coroutines.delay
import kotlinx.coroutines.withTimeoutOrNull

internal val LocalTvTools = compositionLocalOf<TvPlaybackTools?> { null }

internal enum class TvPass { CURRENT, WITHOUT_LIGHT, WITHOUT_CAPTIONS }
internal data class TvPassResult(val pass: TvPass, val drops: Int, val bufferingMs: Long)
internal data class TvComparison(val startMs: Long, val endMs: Long, val passes: List<TvPass>)

internal fun comparisonPlan(position: Long, duration: Long, light: Boolean, captions: Boolean): TvComparison? {
    if (duration < 10_000 || position !in 8_000L..(duration - 1_000) || (!light && !captions)) return null
    return TvComparison(position - 8_000, position, buildList {
        add(TvPass.CURRENT)
        if (light) add(TvPass.WITHOUT_LIGHT)
        if (captions) add(TvPass.WITHOUT_CAPTIONS)
    })
}

/** Do not attribute network stalls or small counter variations to a renderer. */
internal fun lowerDropPass(report: List<TvPassResult>): TvPass? {
    val baseline = report.firstOrNull()?.takeIf { it.pass == TvPass.CURRENT } ?: return null
    if (report.any { it.bufferingMs > 0 }) return null
    val best = report.minByOrNull { it.drops } ?: return null
    return best.pass.takeIf { baseline.drops - best.drops >= 3 && best.drops <= baseline.drops / 2 }
}

/** Only store a bounded class of playback, never filenames, item IDs, subtitle text or server names. */
internal fun deviceClass(mime: String?, height: Int, ass: Boolean): String? {
    if (height <= 0 || mime == null) return null
    val codec = when (mime) {
        "video/av01" -> "av1"
        "video/avc" -> "avc"
        "video/hevc" -> "hevc"
        "video/x-vnd.on2.vp9" -> "vp9"
        else -> "other"
    }
    val size = if (height > 1080) "uhd" else "hd"
    return "$codec-$size-" + if (ass) "ass" else "regular"
}

internal fun softwareVideoHint(name: String?, hint: TvPlaybackHint): Boolean {
    if (hint != TvPlaybackHint.DROPS || name == null) return false
    return name.startsWith("OMX.google.", true) || name.startsWith("c2.android.", true) ||
        name.startsWith("c2.google.", true) || name.startsWith("libdav1d", true)
}

internal fun adaptedAmbient(
    work: TvAmbientWork, warmStart: Boolean, priority: Boolean, pass: TvPass?,
): TvAmbientWork = when {
    priority || pass == TvPass.WITHOUT_LIGHT -> TvAmbientWork.SUSPENDED
    work == TvAmbientWork.NORMAL && warmStart -> TvAmbientWork.REDUCED
    else -> work
}

@OptIn(UnstableApi::class)
internal class TvPlaybackTools(context: Context, private val player: ExoPlayer) {
    private val prefs = context.applicationContext.getSharedPreferences("jms_tv_playback", Context.MODE_PRIVATE)
    private var profile: String? = null
    private var sampleStart = 0L
    private var previousWork = TvAmbientWork.NORMAL
    private var hasDrops = false
    var rememberProfile by mutableStateOf(prefs.getBoolean("adapt", true))
        private set
    var warmStart by mutableStateOf(false)
        private set
    var pass by mutableStateOf<TvPass?>(null)
        private set
    var report by mutableStateOf(emptyList<TvPassResult>())
        private set

    fun reset() {
        profile = null
        warmStart = false
        previousWork = TvAmbientWork.NORMAL
        report = emptyList()
    }

    fun toggleProfile() {
        rememberProfile = !rememberProfile
        prefs.edit().apply {
            if (!rememberProfile) clear()
            putBoolean("adapt", rememberProfile)
        }.apply()
        reset()
    }

    /** A repeated drop window earns one reduced-cost start. Normal adaptive recovery still runs. */
    fun observe(sample: TvPerformanceSample, ambientEnabled: Boolean) {
        if (!ambientEnabled || !rememberProfile) {
            warmStart = false
            profile = null
            return
        }
        if (!player.isPlaying || pass != null) return
        val video = player.videoFormat ?: return
        val key = deviceClass(video.sampleMimeType, video.height,
            player.currentTracks.selectedAssFormat() != null) ?: return
        val now = SystemClock.elapsedRealtime()
        if (profile != key) {
            profile = key
            hasDrops = false
            sampleStart = now
            previousWork = sample.work
            warmStart = prefs.getBoolean(key, false)
        }
        if (sample.hint == TvPlaybackHint.DROPS && sample.work.ordinal > previousWork.ordinal) {
            hasDrops = true
            if (!prefs.getBoolean(key, false)) prefs.edit().putBoolean(key, true).apply()
        }
        previousWork = sample.work
        if (now - sampleStart > 15_000) warmStart = false
        if (!hasDrops && now - sampleStart > 60_000 && sample.hint == TvPlaybackHint.STABLE &&
            prefs.getBoolean(key, false)) prefs.edit().remove(key).apply()
    }

    suspend fun compare(light: Boolean): Boolean {
        if (pass != null || !player.isPlaying || !player.isCurrentMediaItemSeekable ||
            player.isCurrentMediaItemLive || player.isPlayingAd || player.playbackParameters.speed != 1f ||
            player.videoDecoderCounters == null) return false
        val data = VideoPlayerObject.implementation.playbackData.value ?: return false
        if (data.mediaInfo.playbackType !in setOf(PlaybackType.DIRECT, PlaybackType.OFFLINE)) return false
        val media = player.currentMediaItem ?: return false
        val id = RemoteTrackChannel.playbackId ?: return false
        fun sameItem() = VideoPlayerObject.implementation.playbackData.value === data &&
            player.currentMediaItem == media && RemoteTrackChannel.playbackId == id
        val captions = player.currentTracks.isTypeSelected(C.TRACK_TYPE_TEXT)
        val plan = comparisonPlan(player.currentPosition, player.duration, light, captions) ?: return false
        val results = mutableListOf<TvPassResult>()
        var tookOver = false
        var moved = false
        report = emptyList()
        val listener = object : Player.Listener {
            override fun onPositionDiscontinuity(
                oldPosition: Player.PositionInfo, newPosition: Player.PositionInfo, reason: Int,
            ) {
                if (reason == Player.DISCONTINUITY_REASON_SEEK && newPosition.positionMs != plan.startMs)
                    tookOver = true
            }
            override fun onPlayWhenReadyChanged(playWhenReady: Boolean, reason: Int) {
                if (!playWhenReady) tookOver = true
            }
        }
        player.addListener(listener)
        try {
            for (part in plan.passes) {
                if (RemoteTrackChannel.request("allowCompare") != true) {
                    // A remote controller or synchronized group may now own the playback position.
                    tookOver = true
                    return false
                }
                if (!sameItem() || tookOver || !player.playWhenReady) return false
                pass = part
                // Let AndroidView update before seeking. Ignore the seek itself in both counters.
                delay(80L)
                if (!sameItem() || tookOver) return false
                moved = true
                player.seekTo(plan.startMs)
                val result = withTimeoutOrNull(20_000L) {
                    while (!player.isPlaying && sameItem() && !tookOver) delay(80L)
                    if (tookOver || !sameItem()) return@withTimeoutOrNull null
                    val counters = player.videoDecoderCounters ?: return@withTimeoutOrNull null
                    counters.ensureUpdated()
                    val initial = counters.droppedBufferCount
                    var bufferingMs = 0L
                    while (player.currentPosition < plan.endMs) {
                        val begin = SystemClock.elapsedRealtime()
                        val buffering = player.playbackState == Player.STATE_BUFFERING
                        delay(80L)
                        if (tookOver || !sameItem() || player.videoDecoderCounters !== counters ||
                            player.playbackParameters.speed != 1f ||
                            player.currentTracks.isTypeSelected(C.TRACK_TYPE_TEXT) != captions ||
                            player.playbackState == Player.STATE_IDLE) return@withTimeoutOrNull null
                        if (buffering) bufferingMs += SystemClock.elapsedRealtime() - begin
                    }
                    counters.ensureUpdated()
                    TvPassResult(part, counters.droppedBufferCount - initial, bufferingMs).takeIf { it.drops >= 0 }
                } ?: return false
                results.add(result)
            }
            report = results
            return true
        } finally {
            player.removeListener(listener)
            pass = null
            if (moved && !tookOver && sameItem() && player.playbackState != Player.STATE_IDLE)
                player.seekTo(plan.endMs)
        }
    }
}
