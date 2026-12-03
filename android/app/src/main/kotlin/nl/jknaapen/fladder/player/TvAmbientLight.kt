package nl.jknaapen.fladder.player

import android.content.Context
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.LinearGradient
import android.graphics.Paint
import android.graphics.Rect
import android.graphics.Shader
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
import kotlin.coroutines.resume
import kotlin.coroutines.suspendCoroutine
import kotlin.math.roundToInt
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

private const val SAMPLE_WIDTH = 24
private const val SAMPLE_HEIGHT = 14
private const val TV_AMBIENT_MIN_INTERVAL_MS = 300L

internal class TvAmbientCaptureClock {
    private var lastCheckAt = -TV_AMBIENT_MIN_INTERVAL_MS
    private var lastPosition: Long? = null

    fun delayMs(now: Long): Long = (lastCheckAt + TV_AMBIENT_MIN_INTERVAL_MS - now).coerceAtLeast(0)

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

internal enum class AmbientEdge { TOP, BOTTOM, LEFT, RIGHT }

internal data class AmbientBounds(val left: Int, val top: Int, val right: Int, val bottom: Int)

internal fun hasAmbientGutter(width: Int, height: Int, video: AmbientBounds): Boolean =
    width > 0 && height > 0 && video.right > video.left && video.bottom > video.top &&
        video.left < width && video.top < height && video.right > 0 && video.bottom > 0 &&
        (video.left > 1 || video.top > 1 || width - video.right > 1 || height - video.bottom > 1)

internal fun ambientEdgeColors(pixels: IntArray, width: Int, height: Int): IntArray =
    AmbientEdge.entries.map { edge ->
        var red = 0
        var green = 0
        var blue = 0
        var count = 0
        val rows = maxOf(1, height / 3)
        val columns = maxOf(1, width / 3)
        for (y in 0 until height) {
            for (x in 0 until width) {
                val include = when (edge) {
                    AmbientEdge.TOP -> y < rows
                    AmbientEdge.BOTTOM -> y >= height - rows
                    AmbientEdge.LEFT -> x < columns
                    AmbientEdge.RIGHT -> x >= width - columns
                }
                if (include) {
                    val color = pixels[y * width + x]
                    red += (color ushr 16) and 255
                    green += (color ushr 8) and 255
                    blue += color and 255
                    count++
                }
            }
        }
        ((red / count) shl 16) or ((green / count) shl 8) or (blue / count)
    }.toIntArray()

@OptIn(UnstableApi::class)
internal class TvAmbientPlayerView(context: Context) : PlayerView(context) {
    private var ambient: TvAmbientLight? = null

    fun setAmbient(intensity: Double?, spread: Double?) {
        if (intensity == null || spread == null || intensity <= 0 || spread <= 0) {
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
        effect.setAppearance(intensity.toFloat().coerceIn(0f, 1f), spread.toFloat().coerceIn(0f, 1f))
    }
}

@OptIn(UnstableApi::class)
private class TvAmbientLight(
    private val host: FrameLayout,
    private val source: SurfaceView,
    private val player: Player,
) : View(host.context), Player.Listener {
    private val main = Handler(Looper.getMainLooper())
    private val paint = Paint()
    private val sample = Bitmap.createBitmap(SAMPLE_WIDTH, SAMPLE_HEIGHT, Bitmap.Config.ARGB_8888)
    private val pixels = IntArray(SAMPLE_WIDTH * SAMPLE_HEIGHT)
    private var palette: IntArray? = null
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

    fun setAppearance(intensity: Float, reach: Float) {
        if (brightness == intensity && spread == reach) return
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
        palette = null
        super.onDetachedFromWindow()
    }

    override fun onWindowVisibilityChanged(visibility: Int) {
        super.onWindowVisibilityChanged(visibility)
        scheduleCapture()
    }

    override fun onIsPlayingChanged(isPlaying: Boolean) = scheduleCapture()

    override fun onPositionDiscontinuity(oldPosition: Player.PositionInfo, newPosition: Player.PositionInfo, reason: Int) {
        scene++
        captureClock.invalidatePosition()
        scheduleCapture()
    }

    override fun onMediaItemTransition(mediaItem: MediaItem?, reason: Int) {
        scene++
        captureClock.invalidatePosition()
        palette = null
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
        val bounds = Rect()
        source.getDrawingRect(bounds)
        host.offsetDescendantRectToMyCoords(source, bounds)
        return AmbientBounds(bounds.left, bounds.top, bounds.right, bounds.bottom)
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
                }
                if (!palette.contentEquals(colors)) {
                    palette = colors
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
        val colors = palette ?: return
        val video = videoBounds()
        if (!hasAmbientGutter(width, height, video)) return

        val left = video.left.coerceIn(0, width).toFloat()
        val right = video.right.coerceIn(0, width).toFloat()
        val top = video.top.coerceIn(0, height).toFloat()
        val bottom = video.bottom.coerceIn(0, height).toFloat()
        val alpha = (brightness * 255).roundToInt() shl 24
        fun bar(edge: AmbientEdge, x: Float, y: Float, endX: Float, endY: Float) {
            if (x == endX && y == endY) return
            val color = alpha or colors[edge.ordinal]
            paint.shader = LinearGradient(x, y, endX, endY, color, color and 0x00ffffff, Shader.TileMode.CLAMP)
            if (x == endX) {
                canvas.drawRect(0f, minOf(y, endY), width.toFloat(), maxOf(y, endY), paint)
            } else {
                canvas.drawRect(minOf(x, endX), top, maxOf(x, endX), bottom, paint)
            }
        }
        bar(AmbientEdge.TOP, 0f, top, 0f, top * (1f - spread))
        bar(AmbientEdge.BOTTOM, 0f, bottom, 0f, bottom + (height - bottom) * spread)
        bar(AmbientEdge.LEFT, left, 0f, left * (1f - spread), 0f)
        bar(AmbientEdge.RIGHT, right, 0f, right + (width - right) * spread, 0f)
        paint.shader = null
    }
}
