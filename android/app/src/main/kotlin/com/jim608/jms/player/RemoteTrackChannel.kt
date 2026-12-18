package com.jim608.jms.player

import PlayableData
import PlaybackType
import androidx.annotation.OptIn
import androidx.media3.common.C
import androidx.media3.common.Player
import androidx.media3.common.util.UnstableApi
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.exoplayer.trackselection.DefaultTrackSelector
import com.jim608.jms.objects.VideoPlayerObject
import com.jim608.jms.utility.InternalTrack
import com.jim608.jms.utility.clearSubtitleTrack
import com.jim608.jms.utility.findSubtitleTrack
import com.jim608.jms.utility.getAudioTracks
import com.jim608.jms.utility.getSubtitleTracks
import com.jim608.jms.utility.setInternalAudioTrack
import com.jim608.jms.utility.setInternalSubtitleTrack
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import kotlin.coroutines.resume
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.suspendCancellableCoroutine
import kotlinx.coroutines.withTimeoutOrNull

/** In-process only. Never expose playback URLs, credentials or media paths. */
@OptIn(UnstableApi::class)
internal object RemoteTrackChannel {
    val topBottom = MutableStateFlow(true)
    private var owner: BinaryMessenger? = null
    var playbackId: String? = null
        private set
    private var bound: PlayableData? = null
    var timing: TvSubtitleOffset? = null
    var channel: MethodChannel? = null
        private set

    fun attach(messenger: BinaryMessenger) {
        owner?.let { detach(it) }
        owner = messenger
        channel = MethodChannel(messenger, "com.jim608.jms/remote_tracks").also {
            it.setMethodCallHandler { call, result ->
                when (call.method) {
                    "bind" -> {
                        val data = VideoPlayerObject.implementation.playbackData.value
                        bound = data?.takeIf { item -> item.currentItem.id == call.argument<String>("itemId") }
                        playbackId = call.argument("playbackId")
                        topBottom.value = call.argument<Boolean>("ambientTopBottom") ?: true
                        result.success(null)
                    }
                    "tracks" -> result.success(runCatching { tracks(call) }.getOrNull())
                    else -> result.notImplemented()
                }
            }
        }
    }

    fun detach(messenger: BinaryMessenger) {
        if (owner !== messenger) return
        owner = null
        playbackId = null
        bound = null
        channel?.setMethodCallHandler(null)
        channel = null
    }

    /** The channel and Flutter handler are also shared with the next video. Ignore late replies. */
    suspend fun request(method: String, args: Map<String, Any> = emptyMap()): Any? {
        val bridge = channel ?: return null
        val data = bound ?: return null
        val session = playbackId ?: return null
        val host = VideoPlayerObject.implementation
        val itemId = data.currentItem.id
        fun valid() = session == playbackId && data === bound && bridge === channel &&
            host.playbackData.value === data && host.player?.currentMediaItem?.mediaId == itemId
        if (!valid()) return null
        val request = args + mapOf("itemId" to itemId, "playbackId" to session)
        return withTimeoutOrNull(4_000L) {
            suspendCancellableCoroutine { reply ->
                val callback = object : MethodChannel.Result {
                    override fun success(result: Any?) {
                        if (reply.isActive) reply.resume(if (valid()) result else null)
                    }
                    override fun error(code: String, message: String?, details: Any?) = success(null)
                    override fun notImplemented() = success(null)
                }
                try {
                    bridge.invokeMethod(method, request, callback)
                } catch (_: RuntimeException) {
                    callback.success(null)
                }
            }
        }
    }

    private fun ExoPlayer.selected(track: InternalTrack): Boolean {
        val mapped = (trackSelector as? DefaultTrackSelector)?.currentMappedTrackInfo ?: return false
        val group = mapped.getTrackGroups(track.rendererIndex)[track.groupIndex]
        return currentTracks.groups.any {
            it.mediaTrackGroup == group && it.isTrackSelected(track.trackIndex)
        }
    }

    private fun tracks(call: MethodCall): Map<String, Number?>? {
        val host = VideoPlayerObject
        val data = bound ?: return null
        val player = host.implementation.player ?: return null
        if (host.implementation.playbackData.value !== data ||
            playbackId == null || call.argument<String>("playbackId") != playbackId ||
            call.argument<String>("itemId") != data.currentItem.id ||
            player.currentMediaItem?.mediaId != data.currentItem.id ||
            player.playbackState != Player.STATE_READY
        ) return null

        val audio = call.argument<Int>("audio")
        val subtitle = call.argument<Int>("subtitle")
        val offset = call.argument<Number>("offset")?.toLong()
        val audioStreams = data.audioTracks.filter { it.index >= 0 }
        val internalAudio = player.getAudioTracks()
        val text = player.getSubtitleTracks()
        val transcoded = data.mediaInfo.playbackType == PlaybackType.TRANSCODED
        if (audio != null) {
            if (transcoded || internalAudio.size != audioStreams.size) return null
            val track = internalAudio.getOrNull(audioStreams.indexOfFirst { it.index == audio.toLong() }) ?: return null
            player.setInternalAudioTrack(track)
            host.setAudioTrackIndex(audio, init = true)
        }
        if (subtitle != null) {
            if (transcoded) return null
            if (subtitle == -1) {
                player.clearSubtitleTrack()
            } else {
                val track = text.findSubtitleTrack(data.subtitleTracks, subtitle.toLong()) ?: return null
                player.setInternalSubtitleTrack(track)
            }
            host.setSubtitleTrackIndex(subtitle, init = true)
        }
        val selectedAudio = when {
            transcoded && internalAudio.size == 1 && player.selected(internalAudio.single()) ->
                audioStreams.singleOrNull { it.index == data.defaultAudioTrack }?.index
            internalAudio.size == audioStreams.size ->
                internalAudio.indices.singleOrNull { player.selected(internalAudio[it]) }?.let { audioStreams[it].index }
            else -> null
        }
        val selectedSubtitle = when {
            !player.currentTracks.isTypeSelected(C.TRACK_TYPE_TEXT) -> if (transcoded &&
                data.subtitleTracks.any { it.index == data.defaultSubtrack && it.serverRendered == true }
            ) null else -1L
            else -> data.subtitleTracks.singleOrNull { track ->
                text.findSubtitleTrack(data.subtitleTracks, track.index)?.let { player.selected(it) } == true
            }?.index
        }

        val timing = timing
        timing?.refresh()
        if (offset != null) {
            if (offset !in -60000L..60000L || selectedSubtitle == null || selectedSubtitle < 0 ||
                call.argument<Int>("expectedSubtitle")?.toLong() != selectedSubtitle ||
                timing == null || timing.state.value.selection?.index != selectedSubtitle
            ) return null
            timing.setOffset(offset)
        }
        val applied = timing?.state?.value?.takeIf {
            it.selection != null && it.selection.index == selectedSubtitle && it.status == TvSubtitleOffsetStatus.IDLE
        }?.delayAt(player.currentPosition)
        return mapOf("audio" to selectedAudio, "subtitle" to selectedSubtitle, "offset" to applied)
    }
}
