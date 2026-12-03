package nl.jknaapen.fladder.player

import SubtitleSettings
import android.graphics.Color
import android.graphics.Typeface
import android.net.Uri
import android.os.Handler
import android.os.SystemClock
import android.widget.FrameLayout
import androidx.annotation.OptIn
import androidx.compose.runtime.compositionLocalOf
import androidx.media3.common.C
import androidx.media3.common.Format
import androidx.media3.common.MimeTypes
import androidx.media3.common.Player
import androidx.media3.common.text.Cue
import androidx.media3.common.util.UnstableApi
import androidx.media3.datasource.DataSourceInputStream
import androidx.media3.datasource.DataSpec
import androidx.media3.datasource.DefaultDataSource
import androidx.media3.datasource.DefaultHttpDataSource
import androidx.media3.extractor.text.SubtitleParser
import androidx.media3.extractor.text.subrip.SubripParser
import androidx.media3.ui.CaptionStyleCompat
import androidx.media3.ui.SubtitleView
import java.io.ByteArrayOutputStream
import java.io.IOException
import java.io.InputStream
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import nl.jknaapen.fladder.objects.VideoPlayerObject
import nl.jknaapen.fladder.utility.externalFormatId

internal val LocalTvSubtitleOffset = compositionLocalOf<TvSubtitleOffset?> { null }
internal const val TV_SUBTITLE_OFFSET_STEP_MS = 100L
private const val TV_SUBTITLE_MAX_OFFSET_MS = 60_000L
private const val MAX_SRT_BYTES = 2 * 1024 * 1024
private const val MAX_SRT_CUES = 25_000
private const val SRT_READ_DEADLINE_MS = 12_000L
private const val OFFSET_CUE_POLL_MS = 40L

internal fun adjustedSubtitleTime(position: Long, delay: Long): Long = position - delay

internal data class TvSubtitleSelection(
    val mediaId: String,
    val index: Long,
    val srtUri: Uri? = null,
)

internal enum class TvSubtitleOffsetStatus { IDLE, LOADING, FAILED }

internal data class TvSubtitleOffsetState(
    val selection: TvSubtitleSelection? = null,
    val offsetMs: Long = 0,
    val status: TvSubtitleOffsetStatus = TvSubtitleOffsetStatus.IDLE,
) {
    fun select(track: TvSubtitleSelection?): TvSubtitleOffsetState =
        if (track == selection) this else TvSubtitleOffsetState(selection = track)

    fun adjust(offset: Long): TvSubtitleOffsetState = if (selection == null) this
    else copy(offsetMs = offset.coerceIn(-TV_SUBTITLE_MAX_OFFSET_MS, TV_SUBTITLE_MAX_OFFSET_MS),
        status = TvSubtitleOffsetStatus.IDLE)

    val assOffsetMs: Long get() = if (selection != null && selection.srtUri == null) offsetMs else 0L
}

@OptIn(UnstableApi::class)
internal class TvSubtitleOffset(private val player: Player) : Player.Listener {
    private val changes = MutableStateFlow(TvSubtitleOffsetState())
    val state = changes.asStateFlow()

    fun attach() {
        player.addListener(this)
        refresh()
    }

    fun detach() = player.removeListener(this)

    override fun onEvents(player: Player, events: Player.Events) {
        if (events.containsAny(Player.EVENT_MEDIA_ITEM_TRANSITION, Player.EVENT_TRACKS_CHANGED)) refresh()
    }

    fun refresh() {
        changes.value = changes.value.select(selectedSubtitle())
    }

    fun setOffset(millis: Long) {
        refresh()
        changes.value = changes.value.adjust(millis)
    }

    fun shiftOffset(delta: Long) = setOffset(changes.value.offsetMs + delta)

    fun loadStatus(selection: TvSubtitleSelection, status: TvSubtitleOffsetStatus) {
        val current = changes.value
        if (current.selection != selection || current.offsetMs == 0L) return
        changes.value = if (status == TvSubtitleOffsetStatus.FAILED) current.copy(offsetMs = 0, status = status)
        else current.copy(status = status)
    }

    private fun selectedSubtitle(): TvSubtitleSelection? {
        val media = player.currentMediaItem ?: return null
        val data = VideoPlayerObject.implementation.playbackData.value ?: return null
        if (data.currentItem.id != media.mediaId) return null
        val index = VideoPlayerObject.currentSubtitleTrackIndex.value.toLong()
        val track = data.subtitleTracks.firstOrNull { it.index == index && index >= 0 } ?: return null
        if (track.serverRendered == true) return null
        val format = selectedTextFormat() ?: return null
        if (track.external && format.id?.substringAfterLast(':') != track.externalFormatId) return null
        if (format.isSelectedAssTrack(true)) return TvSubtitleSelection(media.mediaId, index)
        if (!track.external || (format.sampleMimeType != MimeTypes.APPLICATION_SUBRIP &&
            format.codecs != MimeTypes.APPLICATION_SUBRIP)
        ) return null
        val srt = media.localConfiguration?.subtitleConfigurations?.firstOrNull {
            it.id == track.externalFormatId && it.mimeType == MimeTypes.APPLICATION_SUBRIP
        } ?: return null
        return TvSubtitleSelection(media.mediaId, index, srt.uri)
    }

    private fun selectedTextFormat(): Format? {
        for (group in player.currentTracks.groups) {
            if (group.type != C.TRACK_TYPE_TEXT || !group.isSelected) continue
            for (index in 0 until group.length) {
                if (group.isTrackSelected(index)) return group.getTrackFormat(index)
            }
        }
        return null
    }
}

internal data class TvTimedCue<T>(val startUs: Long, val endUs: Long, val value: List<T>)

internal class TvSubtitleTimeline<T>(input: List<TvTimedCue<T>>) {
    private val cues = input.filter { it.startUs >= 0 && it.endUs > it.startUs }.sortedBy { it.startUs }
    private val maxEnds = LongArray(cues.size).apply {
        var latest = 0L
        for (index in cues.indices) {
            latest = maxOf(latest, cues[index].endUs)
            this[index] = latest
        }
    }

    fun at(positionUs: Long): List<T> {
        var low = 0
        var high = cues.size
        while (low < high) {
            val middle = (low + high) / 2
            if (cues[middle].startUs <= positionUs) low = middle + 1 else high = middle
        }
        var first = low
        while (first > 0 && maxEnds[first - 1] > positionUs) first--
        if (first == low) return emptyList()
        return buildList {
            for (index in first until low) {
                val cue = cues[index]
                if (cue.endUs > positionUs) addAll(cue.value)
            }
        }
    }
}

internal fun readBoundedTvSubtitle(
    stream: InputStream,
    maximum: Int = MAX_SRT_BYTES,
    checkActive: () -> Unit = {},
): ByteArray {
    val bytes = ByteArrayOutputStream()
    val buffer = ByteArray(8192)
    while (true) {
        checkActive()
        val count = stream.read(buffer)
        if (count < 0) return bytes.toByteArray()
        if (count > maximum - bytes.size()) throw IOException("Subtitle timing file exceeds its read limit")
        bytes.write(buffer, 0, count)
    }
}

@OptIn(UnstableApi::class)
internal class TvSrtSubtitleOverlay(
    private val original: SubtitleView,
    private val player: Player,
    private val timing: TvSubtitleOffset,
) : FrameLayout(original.context), Player.Listener {
    private val captions = SubtitleView(context)
    private val main = Handler(player.applicationLooper)
    private val tick = Runnable(::showCues)
    private val loader = Dispatchers.IO.limitedParallelism(1)
    private var watcher: Job? = null
    private var request: Job? = null
    private var loadedTrack: TvSubtitleSelection? = null
    private var timeline: TvSubtitleTimeline<Cue>? = null
    private var shownCues = emptyList<Cue>()

    init {
        importantForAccessibility = IMPORTANT_FOR_ACCESSIBILITY_NO
        addView(captions, LayoutParams(LayoutParams.MATCH_PARENT, LayoutParams.MATCH_PARENT))
        visibility = GONE
    }

    fun applyStyle(settings: SubtitleSettings?) = captions.applyJmsSubtitleStyle(settings)

    override fun onAttachedToWindow() {
        super.onAttachedToWindow()
        player.addListener(this)
        val scope = CoroutineScope(Dispatchers.Main.immediate)
        watcher = scope.launch {
            timing.state.map { it.selection to it.offsetMs }.distinctUntilChanged().collect { (track, offset) ->
                if (loadedTrack != track) {
                    request?.cancel()
                    request = null
                    loadedTrack = track
                    timeline = null
                }
                val uri = track?.srtUri
                if (uri != null && offset != 0L && timeline == null && request?.isActive != true) {
                    request = scope.launch {
                        timing.loadStatus(track, TvSubtitleOffsetStatus.LOADING)
                        try {
                            timeline = withContext(loader) {
                                val deadline = SystemClock.elapsedRealtime() + SRT_READ_DEADLINE_MS
                                val http = DefaultHttpDataSource.Factory().setConnectTimeoutMs(4_000).setReadTimeoutMs(4_000)
                                val factory = DefaultDataSource.Factory(context, http)
                                val stream = DataSourceInputStream(factory.createDataSource(), DataSpec(uri))
                                val bytes = stream.use {
                                    readBoundedTvSubtitle(it) {
                                        ensureActive()
                                        if (SystemClock.elapsedRealtime() >= deadline) throw IOException("Subtitle timing read timed out")
                                    }
                                }
                                val cues = mutableListOf<TvTimedCue<Cue>>()
                                SubripParser().parse(bytes, SubtitleParser.OutputOptions.allCues()) {
                                    ensureActive()
                                    if (cues.size >= MAX_SRT_CUES) throw IOException("Subtitle timing cue limit exceeded")
                                    cues.add(TvTimedCue(it.startTimeUs, it.endTimeUs, it.cues))
                                }
                                if (cues.isEmpty()) throw IOException("No timed SubRip cues")
                                TvSubtitleTimeline(cues)
                            }
                            timing.loadStatus(track, TvSubtitleOffsetStatus.IDLE)
                            showCues()
                        } catch (cancelled: CancellationException) {
                            throw cancelled
                        } catch (_: Exception) {
                            timing.loadStatus(track, TvSubtitleOffsetStatus.FAILED)
                        }
                    }
                }
                showCues()
            }
        }
    }

    override fun onDetachedFromWindow() {
        player.removeListener(this)
        watcher?.cancel()
        request?.cancel()
        main.removeCallbacks(tick)
        original.alpha = 1f
        super.onDetachedFromWindow()
    }

    override fun onEvents(player: Player, events: Player.Events) {
        if (events.containsAny(Player.EVENT_POSITION_DISCONTINUITY, Player.EVENT_PLAYBACK_STATE_CHANGED,
                Player.EVENT_IS_PLAYING_CHANGED, Player.EVENT_TRACKS_CHANGED, Player.EVENT_MEDIA_ITEM_TRANSITION)) {
            showCues()
        }
    }

    private fun showCues() {
        main.removeCallbacks(tick)
        val state = timing.state.value
        val model = timeline
        if (model == null || state.selection != loadedTrack || state.offsetMs == 0L ||
            player.playbackState == Player.STATE_IDLE || player.playbackState == Player.STATE_ENDED
        ) {
            visibility = GONE
            original.alpha = 1f
            return
        }
        original.alpha = 0f
        visibility = VISIBLE
        val cues = if (player.playbackState == Player.STATE_READY) {
            model.at(adjustedSubtitleTime(player.currentPosition, state.offsetMs) * 1000)
        } else emptyList()
        if (cues != shownCues) {
            shownCues = cues
            captions.setCues(cues)
        }
        if (player.isPlaying) main.postDelayed(tick, OFFSET_CUE_POLL_MS)
    }
}

@OptIn(UnstableApi::class)
internal fun SubtitleView.applyJmsSubtitleStyle(settings: SubtitleSettings?) {
    if (settings != null) {
        setApplyEmbeddedFontSizes(false)
        setFractionalTextSize((settings.fontSize / 1080.0).toFloat().coerceIn(0.01f, 1f))
        setBottomPaddingFraction(settings.verticalOffset.toFloat().coerceIn(0f, 0.5f))
    }
    setStyle(
        CaptionStyleCompat(
            settings?.color?.toInt() ?: Color.WHITE,
            settings?.backgroundColor?.toInt() ?: Color.TRANSPARENT,
            Color.TRANSPARENT,
            CaptionStyleCompat.EDGE_TYPE_OUTLINE,
            settings?.outlineColor?.toInt() ?: Color.BLACK,
            if (settings == null) null else if (settings.fontWeight >= 700) Typeface.DEFAULT_BOLD else Typeface.DEFAULT,
        )
    )
}
