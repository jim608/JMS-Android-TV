package com.jim608.jms.player

import android.content.Context
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.Rect
import android.os.Handler
import android.view.View
import androidx.annotation.OptIn
import androidx.media3.common.C
import androidx.media3.common.Format
import androidx.media3.common.MimeTypes
import androidx.media3.common.Player
import androidx.media3.common.Tracks
import androidx.media3.common.util.Size
import androidx.media3.common.util.UnstableApi
import io.github.peerless2012.ass.AssFrame
import io.github.peerless2012.ass.AssRender
import io.github.peerless2012.ass.AssTexType
import io.github.peerless2012.ass.media.AssHandler
import io.github.peerless2012.ass.media.AssHandlerConfig
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors
import kotlin.concurrent.withLock
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.launch

internal val tvAssRenderConfig = AssHandlerConfig(maxRenderPixels = 1920 * 1080)
private const val ASS_FRAME_INTERVAL_MS = 42L

@OptIn(UnstableApi::class)
internal class TvAssSubtitleOverlay(
    context: Context,
    private val player: Player,
    private val ass: AssHandler,
    private val timing: TvSubtitleOffset,
) : View(context), Player.Listener {
    private val main = Handler(player.applicationLooper)
    private val paint = Paint(Paint.FILTER_BITMAP_FLAG)
    private val destination = Rect()
    private val update = Runnable(::requestFrame)
    private val onRenderChanged: (AssRender?) -> Unit = { main.post { scheduleFrame() } }
    private var worker: ExecutorService? = null
    private var selected: Format? = null
    private var trackRetries = 0
    private var epoch = 0
    private var busy = false
    private var frame: AssFrame? = null
    private var frameSize = Size.ZERO
    private var watchOffset: Job? = null

    override fun onAttachedToWindow() {
        super.onAttachedToWindow()
        selected = player.currentTracks.selectedAssFormat()
        ass.renderCallback = onRenderChanged
        player.addListener(this)
        watchOffset = CoroutineScope(Dispatchers.Main.immediate).launch {
            timing.state.map { it.assOffsetMs to it.curve }.distinctUntilChanged().collect {
                resetFrame()
                scheduleFrame()
            }
        }
        scheduleFrame()
    }

    override fun onDetachedFromWindow() {
        player.removeListener(this)
        watchOffset?.cancel()
        if (ass.renderCallback === onRenderChanged) ass.renderCallback = null
        main.removeCallbacks(update)
        worker?.shutdownNow()
        worker = null
        busy = false
        selected = null
        resetFrame()
        super.onDetachedFromWindow()
    }

    override fun onSizeChanged(w: Int, h: Int, oldw: Int, oldh: Int) {
        ++epoch
        scheduleFrame()
    }

    override fun onEvents(player: Player, events: Player.Events) {
        if (events.contains(Player.EVENT_TRACKS_CHANGED)) {
            val newTrack = player.currentTracks.selectedAssFormat()
            if (selected != newTrack) resetFrame()
            selected = newTrack
        }
        if (events.containsAny(
                Player.EVENT_TRACKS_CHANGED,
                Player.EVENT_MEDIA_ITEM_TRANSITION,
                Player.EVENT_POSITION_DISCONTINUITY,
                Player.EVENT_PLAYBACK_STATE_CHANGED,
                Player.EVENT_IS_PLAYING_CHANGED,
            )
        ) {
            trackRetries = 0
            if (events.containsAny(Player.EVENT_MEDIA_ITEM_TRANSITION, Player.EVENT_POSITION_DISCONTINUITY) ||
                player.playbackState == Player.STATE_BUFFERING
            ) {
                resetFrame()
            }
            scheduleFrame()
        }
    }

    var suppressed = false
        set(value) {
            if (field == value) return
            field = value
            resetFrame()
            scheduleFrame()
        }

    private fun scheduleFrame(delayMillis: Long = 0L) {
        main.removeCallbacks(update)
        if (!suppressed && isAttachedToWindow && selected != null && player.playbackState == Player.STATE_READY) {
            main.postDelayed(update, delayMillis)
        }
    }

    private fun resetFrame() {
        ++epoch
        if (frame == null) return
        frame = null
        invalidate()
    }

    private fun requestFrame() {
        if (busy || width == 0 || height == 0) return
        val render = ass.render
        if (render == null || ass.track == null) {
            if (player.isPlaying || trackRetries++ < 3) scheduleFrame(ASS_FRAME_INTERVAL_MS)
            return
        }
        val surface = ass.surfaceSize
        val size = if (surface.width > 0 && surface.height > 0) {
            ass.computeRenderSize(surface.width, surface.height)
        } else {
            ass.computeRenderSize(width, height)
        }
        val mediaTime = player.currentPosition
        val state = timing.state.value
        val positionMillis = adjustedSubtitleTime(mediaTime, if (state.selection?.srtUri == null) state.delayAt(mediaTime) else 0L)
        if (positionMillis < 0L) {
            if (frame != null) resetFrame()
            if (player.isPlaying) scheduleFrame(ASS_FRAME_INTERVAL_MS)
            return
        }
        val request = epoch
        val needsInitialImage = frame == null
        val library = ass.ass
        val executor = worker ?: Executors.newSingleThreadExecutor().also { worker = it }
        busy = true
        executor.execute {
            // Rasterize one visible frame, using 8-bit masks and a capped canvas.
            val result = library.lock.withLock {
                if (library.released) return@withLock null
                val current = render.renderFrame(positionMillis, AssTexType.BITMAP_ALPHA)
                if (!needsInitialImage || current?.changed != 0) return@withLock current
                // libass may reuse its last image when the same track is re-enabled.
                render.setFrameSize(size.width + 2, size.height)
                render.setFrameSize(size.width, size.height)
                render.renderFrame(positionMillis, AssTexType.BITMAP_ALPHA)
            }
            main.post {
                if (executor !== worker) return@post
                busy = false
                if (request == epoch) {
                    if (result?.changed != 0 && (frame != null || result != null)) {
                        frame = result
                        frameSize = size
                        invalidate()
                    }
                    if (player.isPlaying) scheduleFrame(ASS_FRAME_INTERVAL_MS)
                } else {
                    scheduleFrame()
                }
            }
        }
    }

    override fun onDraw(canvas: Canvas) {
        val images = frame?.images ?: return
        val scaleX = width.toFloat() / frameSize.width
        val scaleY = height.toFloat() / frameSize.height
        for (image in images) {
            val bitmap = image.bitmap ?: continue
            paint.color = (image.color ushr 8) or ((255 - (image.color and 255)) shl 24)
            destination.set(
                (image.x * scaleX).toInt(),
                (image.y * scaleY).toInt(),
                ((image.x + bitmap.width) * scaleX).toInt(),
                ((image.y + bitmap.height) * scaleY).toInt(),
            )
            canvas.drawBitmap(bitmap, null, destination, paint)
        }
    }
}

@OptIn(UnstableApi::class)
internal fun Tracks.selectedAssFormat(): Format? {
    for (group in groups) {
        if (group.type != C.TRACK_TYPE_TEXT || !group.isSelected) continue
        for (index in 0 until group.length) {
            val format = group.getTrackFormat(index)
            if (format.isSelectedAssTrack(group.isTrackSelected(index))) return format
        }
    }
    return null
}

@OptIn(UnstableApi::class)
internal fun Format.isSelectedAssTrack(selected: Boolean): Boolean =
    selected && (sampleMimeType == MimeTypes.TEXT_SSA || codecs == MimeTypes.TEXT_SSA)
