package com.jim608.jms.player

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
import io.flutter.plugin.common.MethodChannel
import com.jim608.jms.objects.VideoPlayerObject
import com.jim608.jms.utility.externalFormatId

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
    val assUri: Uri? = null,
) {
    val timingUri get() = srtUri ?: assUri
}

internal enum class TvSubtitleOffsetStatus { IDLE, LOADING, FAILED }

internal data class TvCueChoice(val startMs: Long, val text: String)

internal data class TvSubtitleOffsetState(
    val selection: TvSubtitleSelection? = null,
    val offsetMs: Long = 0,
    val status: TvSubtitleOffsetStatus = TvSubtitleOffsetStatus.IDLE,
    val anchorMs: Long? = null,
    val choices: List<TvCueChoice>? = null,
    val firstPoint: TvTimingPoint? = null,
    val curve: TvTimingCurve? = null,
    val selectSecond: Boolean = false,
    val invalidPair: Boolean = false,
) {
    fun delayAt(ms: Long) = curve?.offsetAt(ms) ?: offsetMs
    val shifted get() = offsetMs != 0L || curve != null
    fun select(track: TvSubtitleSelection?): TvSubtitleOffsetState =
        if (track == selection) this else TvSubtitleOffsetState(selection = track)

    fun adjust(offset: Long): TvSubtitleOffsetState = if (selection == null) this
    else copy(offsetMs = offset.coerceIn(-TV_SUBTITLE_MAX_OFFSET_MS, TV_SUBTITLE_MAX_OFFSET_MS),
        status = TvSubtitleOffsetStatus.IDLE, firstPoint = null, curve = null, selectSecond = false, invalidPair = false)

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

    private var revision = 0L
    private var loadedSrt: TvSubtitleSelection? = null
    private var pendingEdit: Long? = null

    fun detach() {
        revision++
        player.removeListener(this)
    }

    override fun onEvents(player: Player, events: Player.Events) {
        if (events.containsAny(Player.EVENT_MEDIA_ITEM_TRANSITION, Player.EVENT_TRACKS_CHANGED)) refresh()
    }

    fun refresh() {
        val track = selectedSubtitle()
        if (changes.value.selection == track) return
        val request = ++revision
        loadedSrt = null
        pendingEdit = null
        changes.value = changes.value.select(track)
        val id = RemoteTrackChannel.playbackId ?: return
        if (track == null || RemoteTrackChannel.timing !== this) return
        RemoteTrackChannel.channel?.invokeMethod(
            "timingSelected",
            mapOf("itemId" to track.mediaId, "index" to track.index, "playbackId" to id),
            object : MethodChannel.Result {
                override fun success(result: Any?) {
                    val value = (result as? Number)?.toLong() ?: return
                    if (request == revision && id == RemoteTrackChannel.playbackId &&
                        RemoteTrackChannel.timing === this@TvSubtitleOffset && selectedSubtitle() == track
                    ) setOffset(value)
                }
                override fun error(code: String, message: String?, details: Any?) = Unit
                override fun notImplemented() = Unit
            },
        )
    }

    fun setOffset(millis: Long) {
        refresh()
        revision++
        pendingEdit = null
        changes.value = changes.value.adjust(millis).copy(anchorMs = null, choices = null)
    }

    fun shiftOffset(delta: Long) = setUserOffset(changes.value.offsetMs + delta)

    fun setUserOffset(millis: Long) {
        setOffset(millis)
        val track = changes.value.selection ?: return
        // A non-zero external SRT offset is not applied until parsing succeeds.
        if (track.srtUri != null && millis != 0L && loadedSrt != track) {
            pendingEdit = revision
            return
        }
        reportEdit(track)
    }

    private fun reportEdit(track: TvSubtitleSelection) {
        val id = RemoteTrackChannel.playbackId ?: return
        if (RemoteTrackChannel.timing !== this) return
        RemoteTrackChannel.channel?.invokeMethod(
            "timingChanged",
            mapOf("itemId" to track.mediaId, "index" to track.index, "playbackId" to id,
                "offset" to changes.value.offsetMs),
        )
    }

    fun showChoices(second: Boolean = false) {
        refresh()
        if (changes.value.selection?.timingUri == null || (second && changes.value.firstPoint == null)) return
        changes.value = changes.value.copy(anchorMs = player.currentPosition, choices = null,
            selectSecond = second, invalidPair = false, status = TvSubtitleOffsetStatus.LOADING)
    }

    fun dismissChoices() {
        val current = changes.value
        changes.value = current.copy(anchorMs = null, choices = null,
            status = if (current.selection?.srtUri == null || !current.shifted) TvSubtitleOffsetStatus.IDLE else current.status)
    }

    fun publishChoices(selection: TvSubtitleSelection, timeline: TvSubtitleTimeline<Cue>) {
        val current = changes.value
        val anchor = current.anchorMs ?: return
        if (current.selection != selection || current.choices != null) return
        val choices = timeline.nearby(anchor, current.delayAt(anchor)).mapNotNull { cue ->
            val text = cue.value.mapNotNull { it.text }.joinToString(" ").trim().take(180)
            if (text.isEmpty()) null else TvCueChoice(cue.startUs / 1000, text)
        }
        changes.value = current.copy(choices = choices, status = TvSubtitleOffsetStatus.IDLE)
    }

    fun align(snapshot: TvSubtitleOffsetState, cue: TvCueChoice) {
        val anchor = snapshot.anchorMs ?: return
        refresh()
        if (snapshot !== changes.value || snapshot.choices?.contains(cue) != true) return
        val point = TvTimingPoint(anchor, cue.startMs)
        val first = snapshot.firstPoint
        if (snapshot.selectSecond && first != null) {
            val curve = TvTimingCurve.between(first, point)
            if (curve == null) {
                changes.value = snapshot.copy(anchorMs = null, choices = null, invalidPair = true)
                return
            }
            revision++
            pendingEdit = null
            changes.value = snapshot.copy(anchorMs = null, choices = null, curve = curve,
                selectSecond = false, invalidPair = false)
        } else {
            setUserOffset(point.offset)
            changes.value = changes.value.copy(firstPoint = point)
        }
    }

    fun loadStatus(selection: TvSubtitleSelection, status: TvSubtitleOffsetStatus) {
        val current = changes.value
        if (current.selection != selection) return
        if (selection.assUri != null) {
            if (current.anchorMs != null) changes.value = current.copy(status = status)
            return
        }
        if (status == TvSubtitleOffsetStatus.IDLE) {
            loadedSrt = selection
            if (pendingEdit == revision) reportEdit(selection)
            pendingEdit = null
        } else if (status == TvSubtitleOffsetStatus.FAILED) {
            pendingEdit = null
            loadedSrt = null
        }
        if (!current.shifted && current.anchorMs == null) return
        changes.value = if (status == TvSubtitleOffsetStatus.FAILED) current.adjust(0).copy(status = status)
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
        if (format.isSelectedAssTrack(true)) {
            val uri = if (track.external) media.localConfiguration?.subtitleConfigurations?.firstOrNull {
                it.id == track.externalFormatId
            }?.uri else null
            return TvSubtitleSelection(media.mediaId, index, assUri = uri)
        }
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

    fun nearby(anchorMs: Long, offsetMs: Long): List<TvTimedCue<T>> {
        val sourceTime = adjustedSubtitleTime(anchorMs, offsetMs)
        val eligible = cues.filter { it.startUs / 1000 - anchorMs in -TV_SUBTITLE_MAX_OFFSET_MS..TV_SUBTITLE_MAX_OFFSET_MS }
        val center = eligible.indexOfLast { it.startUs / 1000 <= sourceTime }.coerceAtLeast(0)
        val first = (center - 1).coerceIn(0, (eligible.size - 3).coerceAtLeast(0))
        return eligible.drop(first).take(3)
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
            timing.state.map { Triple(it.selection, it.offsetMs to it.curve, it.anchorMs) }
                .distinctUntilChanged().collect { (track, shift, anchor) ->
                val shifted = shift.first != 0L || shift.second != null
                if (loadedTrack != track) {
                    request?.cancel()
                    request = null
                    loadedTrack = track
                    timeline = null
                }
                val uri = track?.timingUri
                if (track != null && anchor != null) timeline?.let { timing.publishChoices(track, it) }
                if (track != null && uri != null && ((shifted && track.srtUri != null) || anchor != null) && timeline == null && request?.isActive != true) {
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
                                if (track.assUri != null) {
                                    val lines = assDialogues(bytes) {
                                        ensureActive()
                                        if (SystemClock.elapsedRealtime() >= deadline) throw IOException("Timing deadline")
                                    }
                                    for (line in lines) {
                                        val cue = Cue.Builder().setText(line.value.first()).build()
                                        cues.add(TvTimedCue(line.startUs, line.endUs, listOf(cue)))
                                    }
                                } else SubripParser().parse(bytes, SubtitleParser.OutputOptions.allCues()) {
                                    ensureActive()
                                    if (cues.size >= MAX_SRT_CUES) throw IOException("Subtitle timing cue limit exceeded")
                                    cues.add(TvTimedCue(it.startTimeUs, it.endTimeUs, it.cues))
                                }
                                if (cues.isEmpty()) throw IOException("No timed text cues")
                                TvSubtitleTimeline(cues)
                            }
                            timing.loadStatus(track, TvSubtitleOffsetStatus.IDLE)
                            timeline?.let { timing.publishChoices(track, it) }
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

    var suppressed = false
        set(value) {
            if (field == value) return
            field = value
            showCues()
        }

    private fun showCues() {
        main.removeCallbacks(tick)
        val state = timing.state.value
        val model = timeline
        if (suppressed || model == null || state.selection != loadedTrack || state.selection?.srtUri == null || !state.shifted ||
            player.playbackState == Player.STATE_IDLE || player.playbackState == Player.STATE_ENDED
        ) {
            visibility = GONE
            original.alpha = 1f
            return
        }
        original.alpha = 0f
        visibility = VISIBLE
        val cues = if (player.playbackState == Player.STATE_READY) {
            val position = player.currentPosition
            model.at(adjustedSubtitleTime(position, state.delayAt(position)) * 1000)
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
