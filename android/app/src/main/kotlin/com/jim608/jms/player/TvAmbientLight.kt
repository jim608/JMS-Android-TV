package com.jim608.jms.player

import SubtitleSettings
import android.content.Context
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.Rect
import android.graphics.RectF
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.view.PixelCopy
import android.view.Surface
import android.view.SurfaceView
import android.view.View
import android.widget.FrameLayout
import androidx.annotation.OptIn
import androidx.media3.common.MediaItem
import androidx.media3.common.Player
import androidx.media3.common.util.UnstableApi
import androidx.media3.ui.PlayerView
import io.github.peerless2012.ass.media.AssHandler
import kotlin.coroutines.resume
import kotlin.coroutines.suspendCoroutine
import kotlin.math.roundToInt
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

private const val SAMPLE_WIDTH = 24
private const val SAMPLE_HEIGHT = 14
internal const val AMBIENT_EDGE_SEGMENTS = 8
internal const val AMBIENT_FADE_STEPS = 16
private const val TV_AMBIENT_MIN_INTERVAL_MS = 300L
private const val TV_AMBIENT_FADE_MS = TV_AMBIENT_MIN_INTERVAL_MS

internal class TvAmbientCaptureClock {
    var reduced = false
    private var lastCheckAt = -TV_AMBIENT_MIN_INTERVAL_MS
    private var lastPosition: Long? = null

    fun delayMs(now: Long): Long {
        val interval = if (reduced) TV_AMBIENT_MIN_INTERVAL_MS * 3 else TV_AMBIENT_MIN_INTERVAL_MS
        return (lastCheckAt + interval - now).coerceAtLeast(0)
    }

    fun beginSample(now: Long, position: Long): Boolean {
        if (delayMs(now) > 0) return false
        lastCheckAt = now
        if (position == lastPosition) return false
        lastPosition = position
        return true
    }

    fun invalidatePosition() {
        lastPosition = null
    }
}

internal enum class AmbientEdge(val horizontal: Boolean, val samplesFromStart: Boolean) {
    TOP(true, true),
    BOTTOM(true, false),
    LEFT(false, true),
    RIGHT(false, false),
}

internal class TvAmbientPalette {
    private val from = IntArray(AmbientEdge.entries.size * AMBIENT_EDGE_SEGMENTS)
    private val displayed = IntArray(from.size)
    private var target: IntArray? = null
    private var fadeStartedAt: Long? = null

    val isFading: Boolean get() = fadeStartedAt != null

    fun setTarget(colors: IntArray, now: Long): Boolean {
        if (target.contentEquals(colors)) return false
        if (target == null) colors.copyInto(displayed)
        displayed.copyInto(from)
        target = colors
        fadeStartedAt = now.takeUnless { from.contentEquals(colors) }
        return true
    }

    fun frame(now: Long): IntArray? {
        val colors = target ?: return null
        val start = fadeStartedAt ?: return displayed
        val elapsed = (now - start).coerceAtLeast(0)
        if (elapsed >= TV_AMBIENT_FADE_MS) {
            colors.copyInto(displayed)
            fadeStartedAt = null
        } else {
            val progress = elapsed.toFloat() / TV_AMBIENT_FADE_MS
            val blend = progress * progress * (3f - 2f * progress)
            for (index in displayed.indices) {
                val first = from[index]
                val last = colors[index]
                fun channel(shift: Int): Int {
                    val begin = (first ushr shift) and 255
                    val end = (last ushr shift) and 255
                    return (begin + (end - begin) * blend).roundToInt()
                }
                displayed[index] = (channel(16) shl 16) or (channel(8) shl 8) or channel(0)
            }
        }
        return displayed
    }

    fun freeze() {
        if (!isFading) return
        target = displayed.copyOf()
        fadeStartedAt = null
    }

    fun clear() {
        target = null
        fadeStartedAt = null
    }
}

internal fun writeAmbientStrip(edge: AmbientEdge, colors: IntArray, pixels: IntArray) {
    val fadeStride = if (edge.horizontal) AMBIENT_EDGE_SEGMENTS else 1
    val colorStride = if (edge.horizontal) 1 else AMBIENT_FADE_STEPS
    val lastStep = AMBIENT_FADE_STEPS - 1
    for (step in 0 until AMBIENT_FADE_STEPS) {
        val opacity = if (edge.samplesFromStart) step else lastStep - step
        val alpha = (opacity * 255 / lastStep) shl 24
        for (segment in colors.indices) {
            pixels[step * fadeStride + segment * colorStride] = alpha or colors[segment]
        }
    }
}

private class AmbientColorStrip(private val edge: AmbientEdge) {
    private val width = if (edge.horizontal) AMBIENT_EDGE_SEGMENTS else AMBIENT_FADE_STEPS
    private val height = if (edge.horizontal) AMBIENT_FADE_STEPS else AMBIENT_EDGE_SEGMENTS
    private val pixels = IntArray(width * height)
    private val lastColors = IntArray(AMBIENT_EDGE_SEGMENTS) { -1 }
    private val bitmap = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888)

    fun bitmapFor(colors: IntArray): Bitmap {
        val offset = edge.ordinal * AMBIENT_EDGE_SEGMENTS
        if (lastColors.indices.any { lastColors[it] != colors[offset + it] }) {
            colors.copyInto(lastColors, startIndex = offset, endIndex = offset + AMBIENT_EDGE_SEGMENTS)
            writeAmbientStrip(edge, lastColors, pixels)
            bitmap.setPixels(pixels, 0, width, 0, 0, width, height)
        }
        return bitmap
    }
}

internal data class AmbientBounds(val left: Int, val top: Int, val right: Int, val bottom: Int)

internal fun hasAmbientGutter(width: Int, height: Int, video: AmbientBounds): Boolean =
    width > 0 && height > 0 && video.right > video.left && video.bottom > video.top &&
        video.left < width && video.top < height && video.right > 0 && video.bottom > 0 &&
        (video.left > 1 || video.top > 1 || width - video.right > 1 || height - video.bottom > 1)

internal fun ambientEdgeColors(pixels: IntArray, width: Int, height: Int): IntArray {
    val colors = IntArray(AmbientEdge.entries.size * AMBIENT_EDGE_SEGMENTS)
    for (edge in AmbientEdge.entries) {
        val length = if (edge.horizontal) width else height
        val crossSize = if (edge.horizontal) height else width
        val depth = maxOf(1, crossSize / 6)
        val startDepth = if (edge.samplesFromStart) 0 else crossSize - depth
        for (segment in 0 until AMBIENT_EDGE_SEGMENTS) {
            // Overlap neighboring windows before the strip is scaled with bilinear filtering.
            val begin = maxOf(0, segment * length / AMBIENT_EDGE_SEGMENTS - 1)
            val end = minOf(length, (segment + 1) * length / AMBIENT_EDGE_SEGMENTS + 1)
            var red = 0
            var green = 0
            var blue = 0
            for (along in begin until end) {
                for (across in startDepth until startDepth + depth) {
                    val color = if (edge.horizontal) pixels[across * width + along]
                    else pixels[along * width + across]
                    red += (color ushr 16) and 255
                    green += (color ushr 8) and 255
                    blue += color and 255
                }
            }
            val count = (end - begin) * depth
            colors[edge.ordinal * AMBIENT_EDGE_SEGMENTS + segment] =
                ((red / count) shl 16) or ((green / count) shl 8) or (blue / count)
        }
    }
    return colors
}

@OptIn(UnstableApi::class)
internal class TvAmbientPlayerView(context: Context) : PlayerView(context) {
    private var ambient: TvAmbientLight? = null
    private var shiftedSubtitles: TvSrtSubtitleOverlay? = null

    fun installSubtitleTiming(playback: Player, ass: AssHandler, timing: TvSubtitleOffset) {
        val subtitles = subtitleView ?: return
        subtitles.addView(TvAssSubtitleOverlay(context, playback, ass, timing))
        val host = subtitles.parent as? FrameLayout ?: return
        shiftedSubtitles = TvSrtSubtitleOverlay(subtitles, playback, timing).also {
            host.addView(it, host.indexOfChild(subtitles) + 1,
                LayoutParams(LayoutParams.MATCH_PARENT, LayoutParams.MATCH_PARENT))
        }
    }

    fun applyShiftedSubtitleStyle(settings: SubtitleSettings?) {
        shiftedSubtitles?.applyStyle(settings)
    }

    fun setAmbient(intensity: Double?, spread: Double?, work: TvAmbientWork = TvAmbientWork.NORMAL) {
        if (work == TvAmbientWork.SUSPENDED || intensity == null || spread == null || intensity <= 0 || spread <= 0) {
            ambient?.let(::removeView)
            ambient = null
            return
        }
        val source = videoSurfaceView as? SurfaceView ?: return
        val playback = player ?: return
        val effect = ambient ?: TvAmbientLight(this, source, playback).also {
            addView(it, 0, LayoutParams(LayoutParams.MATCH_PARENT, LayoutParams.MATCH_PARENT))
            ambient = it
        }
        effect.setAppearance(intensity.toFloat().coerceIn(0f, 1f), spread.toFloat().coerceIn(0f, 1f),
            work == TvAmbientWork.REDUCED)
    }
}

@OptIn(UnstableApi::class)
private class TvAmbientLight(
    private val host: FrameLayout,
    private val source: SurfaceView,
    private val player: Player,
) : View(host.context), Player.Listener {
    private val main = Handler(Looper.getMainLooper())
    private val paint = Paint(Paint.FILTER_BITMAP_FLAG)
    private val strips = AmbientEdge.entries.map(::AmbientColorStrip)
    private val barBounds = RectF()
    private val sourceBounds = Rect()
    private val sample = Bitmap.createBitmap(SAMPLE_WIDTH, SAMPLE_HEIGHT, Bitmap.Config.ARGB_8888)
    private val pixels = IntArray(SAMPLE_WIDTH * SAMPLE_HEIGHT)
    private val palette = TvAmbientPalette()
    private var brightness = 0f
    private var spread = 0f
    private val captureClock = TvAmbientCaptureClock()
    private var copying = false
    private var unavailable = false
    private var waitingForFrame = false
    private var scene = 0
    private val scheduledCopy = Runnable(::capture)
    private val layoutChange = OnLayoutChangeListener { _, _, _, _, _, _, _, _, _ ->
        scheduleCapture()
        invalidate()
    }

    init {
        importantForAccessibility = IMPORTANT_FOR_ACCESSIBILITY_NO
    }

    fun setAppearance(intensity: Float, reach: Float, reduced: Boolean) {
        if (brightness == intensity && spread == reach && captureClock.reduced == reduced) return
        captureClock.reduced = reduced
        brightness = intensity
        spread = reach
        scheduleCapture()
        invalidate()
    }

    override fun onAttachedToWindow() {
        super.onAttachedToWindow()
        player.addListener(this)
        host.addOnLayoutChangeListener(layoutChange)
        source.addOnLayoutChangeListener(layoutChange)
        scheduleCapture()
    }

    override fun onDetachedFromWindow() {
        player.removeListener(this)
        host.removeOnLayoutChangeListener(layoutChange)
        source.removeOnLayoutChangeListener(layoutChange)
        removeCallbacks(scheduledCopy)
        scene++
        captureClock.invalidatePosition()
        palette.clear()
        super.onDetachedFromWindow()
    }

    override fun onWindowVisibilityChanged(visibility: Int) {
        super.onWindowVisibilityChanged(visibility)
        if (visibility != VISIBLE) palette.freeze()
        scheduleCapture()
    }

    override fun onIsPlayingChanged(isPlaying: Boolean) {
        if (!isPlaying) {
            scene++
            palette.freeze()
        }
        scheduleCapture()
    }

    override fun onPositionDiscontinuity(oldPosition: Player.PositionInfo, newPosition: Player.PositionInfo, reason: Int) {
        scene++
        captureClock.invalidatePosition()
        palette.freeze()
        scheduleCapture()
    }

    override fun onMediaItemTransition(mediaItem: MediaItem?, reason: Int) {
        scene++
        captureClock.invalidatePosition()
        palette.clear()
        unavailable = false
        waitingForFrame = true
        invalidate()
        scheduleCapture()
    }

    override fun onRenderedFirstFrame() {
        scene++
        captureClock.invalidatePosition()
        unavailable = false
        waitingForFrame = false
        scheduleCapture()
    }

    private fun videoBounds(): AmbientBounds {
        source.getDrawingRect(sourceBounds)
        host.offsetDescendantRectToMyCoords(source, sourceBounds)
        return AmbientBounds(sourceBounds.left, sourceBounds.top, sourceBounds.right, sourceBounds.bottom)
    }

    private fun shouldCapture(): Boolean =
        isAttachedToWindow && isShown && windowVisibility == VISIBLE && !copying && !unavailable &&
            !waitingForFrame && brightness > 0 && spread > 0 && player.isPlaying && source.holder.surface.isValid &&
            hasAmbientGutter(width, height, videoBounds())

    private fun scheduleCapture() {
        removeCallbacks(scheduledCopy)
        if (shouldCapture()) {
            postDelayed(scheduledCopy, captureClock.delayMs(SystemClock.uptimeMillis()))
        }
    }

    private fun capture() {
        if (!shouldCapture()) return
        if (!captureClock.beginSample(SystemClock.uptimeMillis(), player.currentPosition)) {
            scheduleCapture()
            return
        }
        copying = true
        val capturedScene = scene
        val surface = source.holder.surface
        CoroutineScope(Dispatchers.Main.immediate).launch {
            // Android 11 may block inside PixelCopy before its callback is queued.
            val (status, colors) = withContext(Dispatchers.IO) {
                val status = copyFrame(surface)
                val colors = if (status == PixelCopy.SUCCESS) {
                    sample.getPixels(pixels, 0, SAMPLE_WIDTH, 0, 0, SAMPLE_WIDTH, SAMPLE_HEIGHT)
                    ambientEdgeColors(pixels, SAMPLE_WIDTH, SAMPLE_HEIGHT)
                } else null
                status to colors
            }
            copying = false
            if (capturedScene == scene && shouldCapture()) {
                if (status == PixelCopy.ERROR_SOURCE_INVALID || status == PixelCopy.ERROR_DESTINATION_INVALID) {
                    unavailable = true
                    palette.clear()
                    invalidate()
                } else if (colors != null && palette.setTarget(colors, SystemClock.uptimeMillis())) {
                    invalidate()
                }
            }
            scheduleCapture()
        }
    }

    private suspend fun copyFrame(surface: Surface): Int = suspendCoroutine { result ->
        try {
            PixelCopy.request(surface, sample, result::resume, main)
        } catch (_: RuntimeException) {
            result.resume(PixelCopy.ERROR_SOURCE_INVALID)
        }
    }

    override fun onDraw(canvas: Canvas) {
        val video = videoBounds()
        if (!hasAmbientGutter(width, height, video)) return
        val colors = palette.frame(SystemClock.uptimeMillis()) ?: return

        val left = video.left.coerceIn(0, width).toFloat()
        val right = video.right.coerceIn(0, width).toFloat()
        val top = video.top.coerceIn(0, height).toFloat()
        val bottom = video.bottom.coerceIn(0, height).toFloat()
        paint.alpha = (brightness * 255).roundToInt()
        fun bar(edge: AmbientEdge, x: Float, y: Float, endX: Float, endY: Float) {
            if (x == endX && y == endY) return
            if (x == endX) {
                barBounds.set(0f, minOf(y, endY), width.toFloat(), maxOf(y, endY))
            } else {
                barBounds.set(minOf(x, endX), top, maxOf(x, endX), bottom)
            }
            canvas.drawBitmap(strips[edge.ordinal].bitmapFor(colors), null, barBounds, paint)
        }
        bar(AmbientEdge.TOP, 0f, top, 0f, top * (1f - spread))
        bar(AmbientEdge.BOTTOM, 0f, bottom, 0f, bottom + (height - bottom) * spread)
        bar(AmbientEdge.LEFT, left, 0f, left * (1f - spread), 0f)
        bar(AmbientEdge.RIGHT, right, 0f, right + (width - right) * spread, 0f)
        if (palette.isFading) postInvalidateOnAnimation()
    }
}
