package com.jim608.jms.player

import PlaybackType
import android.os.SystemClock
import androidx.annotation.OptIn
import androidx.compose.runtime.compositionLocalOf
import androidx.media3.common.Player
import androidx.media3.common.util.UnstableApi
import androidx.media3.exoplayer.ExoPlayer
import com.jim608.jms.objects.VideoPlayerObject

internal enum class TvAmbientWork { NORMAL, REDUCED, SUSPENDED }

internal enum class TvPlaybackHint { WAITING, STABLE, BUFFERING, NETWORK, TRANSCODE, DROPS }

internal data class TvPerformanceSample(
    val work: TvAmbientWork = TvAmbientWork.NORMAL,
    val hint: TvPlaybackHint = TvPlaybackHint.WAITING,
    val dropped: Int = 0,
    val ass: Boolean = false,
)

internal val LocalTvPerformance = compositionLocalOf { TvPerformanceSample() }

/** Local, per-player state. No reporting, track changes or decoder overrides. */
internal class TvPlaybackPerformance {
    private var sample = TvPerformanceSample()
    private var lastAt: Long? = null
    private var lastCount: Int? = null
    private var lastIssue: Long? = null
    private var waitingSince: Long? = null
    private var started = false
    private var bad = 0
    private var clear = 0

    fun interrupt() {
        lastAt = null
        lastCount = null
        waitingSince = null
        bad = 0
        clear = 0
    }

    fun reset() {
        interrupt()
        sample = TvPerformanceSample()
        lastIssue = null
        started = false
    }

    @OptIn(UnstableApi::class)
    fun tick(player: ExoPlayer): TvPerformanceSample {
        val data = VideoPlayerObject.implementation.playbackData.value
        val index = VideoPlayerObject.currentSubtitleTrackIndex.value.toLong()
        return observe(
            now = SystemClock.elapsedRealtime(),
            playing = player.isPlaying,
            waiting = player.playWhenReady && player.playbackState == Player.STATE_BUFFERING,
            aheadMs = player.totalBufferedDuration,
            method = data?.mediaInfo?.playbackType,
            ass = index >= 0 && data?.subtitleTracks?.firstOrNull { it.index == index }?.codec?.lowercase() in setOf("ass", "ssa"),
        ) {
            runCatching {
                player.videoDecoderCounters?.let {
                    it.ensureUpdated()
                    it.droppedBufferCount
                }
            }.getOrNull()
        }
    }

    internal fun observe(
        now: Long,
        playing: Boolean,
        waiting: Boolean,
        aheadMs: Long,
        method: PlaybackType?,
        ass: Boolean,
        readDrops: () -> Int?,
    ): TvPerformanceSample {
        if (!playing) {
            val since = waitingSince ?: now
            interrupt()
            if (waiting && started) {
                waitingSince = since
                if (now - since >= 2_000L) {
                    lastIssue = now
                    val hint = when {
                        aheadMs !in 0L until 1_500L -> TvPlaybackHint.BUFFERING
                        method == PlaybackType.TRANSCODED -> TvPlaybackHint.TRANSCODE
                        method == PlaybackType.DIRECT || method == PlaybackType.TV -> TvPlaybackHint.NETWORK
                        else -> TvPlaybackHint.BUFFERING
                    }
                    sample = TvPerformanceSample(sample.work, hint)
                }
            }
            return sample
        }
        waitingSince = null
        started = true
        if (lastAt?.let { now - it < 3_000L } == true) return sample
        if (lastAt?.let { now - it > 6_000L } == true) interrupt()
        val count = readDrops()?.takeIf { it >= 0 }
        val previous = lastCount
        lastAt = now
        lastCount = count
        val drops = if (previous != null && count != null && count >= previous) count - previous else null
        bad = if (drops != null && drops >= 3) bad + 1 else 0
        clear = if (drops == 0) clear + 1 else 0
        var work = sample.work
        if (bad >= 2) {
            work = if (work == TvAmbientWork.NORMAL) TvAmbientWork.REDUCED else TvAmbientWork.SUSPENDED
            bad = 0
        } else if (clear >= 4) {
            work = if (work == TvAmbientWork.SUSPENDED) TvAmbientWork.REDUCED else TvAmbientWork.NORMAL
            clear = 0
        }
        sample = when {
            drops != null && drops >= 3 -> {
                lastIssue = now
                TvPerformanceSample(work, TvPlaybackHint.DROPS, drops, ass)
            }
            lastIssue?.let { now - it < 12_000L } == true -> sample.copy(work = work)
            drops == null -> TvPerformanceSample(work)
            else -> TvPerformanceSample(work, TvPlaybackHint.STABLE)
        }
        return sample
    }
}
