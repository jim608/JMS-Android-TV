package com.jim608.jms.player

import PlaybackState
import android.app.ActivityManager
import android.os.Handler
import android.os.Looper
import android.view.ViewGroup
import android.view.WindowManager
import androidx.activity.compose.LocalActivity
import androidx.annotation.OptIn
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.displayCutoutPadding
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.compositionLocalOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.viewinterop.AndroidView
import androidx.core.content.getSystemService
import androidx.core.os.postDelayed
import androidx.media3.common.AudioAttributes
import androidx.media3.common.C
import androidx.media3.common.Format
import androidx.media3.common.Player
import androidx.media3.common.TrackSelectionParameters
import androidx.media3.common.Tracks
import androidx.media3.common.util.UnstableApi
import androidx.media3.datasource.DefaultDataSource
import androidx.media3.datasource.DefaultHttpDataSource
import androidx.media3.exoplayer.DecoderCounters
import androidx.media3.exoplayer.DecoderReuseEvaluation
import androidx.media3.exoplayer.DefaultLoadControl
import androidx.media3.exoplayer.DefaultRenderersFactory
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.exoplayer.analytics.AnalyticsListener
import androidx.media3.exoplayer.source.DefaultMediaSourceFactory
import androidx.media3.exoplayer.trackselection.DefaultTrackSelector
import androidx.media3.extractor.DefaultExtractorsFactory
import androidx.media3.extractor.ts.TsExtractor
import androidx.media3.ui.AspectRatioFrameLayout
import androidx.media3.ui.PlayerView
import io.github.peerless2012.ass.media.AssHandler
import io.github.peerless2012.ass.media.kt.buildWithAssSupport
import io.github.peerless2012.ass.media.kt.withAssMkvSupport
import io.github.peerless2012.ass.media.parser.AssSubtitleParserFactory
import io.github.peerless2012.ass.media.type.AssRenderType

import com.jim608.jms.composables.overlays.guide.GuideOverlay
import com.jim608.jms.composables.overlays.NextUpOverlay
import com.jim608.jms.messengers.properlySetSubAndAudioTracks
import com.jim608.jms.objects.PlayerSettingsObject
import com.jim608.jms.objects.VideoPlayerObject
import com.jim608.jms.utility.AllowedOrientations
import com.jim608.jms.utility.conditional
import com.jim608.jms.utility.getAudioTracks
import com.jim608.jms.utility.getSubtitleTracks
import com.jim608.jms.utility.leanBackEnabled
import kotlin.time.Duration.Companion.seconds

val LocalPlayer = compositionLocalOf<ExoPlayer?> { null }

private const val LOW_RESOURCE_BUFFER_BYTES = 64 * 1024 * 1024

@OptIn(UnstableApi::class)
@Composable
internal fun ExoPlayer(
    controls: @Composable (
        player: ExoPlayer,
    ) -> Unit,
) {
    val videoHost = VideoPlayerObject
    val context = LocalContext.current
    val isTvDevice = leanBackEnabled(context)
    var tvPlaybackOutput by remember { mutableStateOf(if (isTvDevice) TvPlaybackOutput() else null) }
    val tvAssHandler = remember {
        if (isTvDevice) AssHandler(AssRenderType.OVERLAY_CANVAS, tvAssRenderConfig) else null
    }

    val exoPlayer = remember {
        val extractorsFactory = DefaultExtractorsFactory().apply {
            val isLowRamDevice = context.getSystemService<ActivityManager>()?.isLowRamDevice == true
            setTsExtractorTimestampSearchBytes(
                if (isLowRamDevice) TsExtractor.TS_PACKET_SIZE * 1800 else TsExtractor.DEFAULT_TIMESTAMP_SEARCH_BYTES
            )
            setConstantBitrateSeekingEnabled(true)
            setConstantBitrateSeekingAlwaysEnabled(true)
        }
        val dataSourceFactory = DefaultDataSource.Factory(context, DefaultHttpDataSource.Factory())
        val audioAttributes = AudioAttributes.Builder()
            .setUsage(C.USAGE_MEDIA)
            .setContentType(C.AUDIO_CONTENT_TYPE_MOVIE)
            .build()
        val renderersFactory = DefaultRenderersFactory(context)
            .setExtensionRendererMode(DefaultRenderersFactory.EXTENSION_RENDERER_MODE_ON)
            .setEnableDecoderFallback(true)
        val trackSelector = DefaultTrackSelector(context).apply {
            setParameters(buildUponParameters().apply {
                setAudioOffloadPreferences(
                    TrackSelectionParameters.AudioOffloadPreferences.DEFAULT.buildUpon().apply {
                        setAudioOffloadMode(TrackSelectionParameters.AudioOffloadPreferences.AUDIO_OFFLOAD_MODE_ENABLED)
                    }.build()
                )
                setTunnelingEnabled(PlayerSettingsObject.settings.value?.enableTunneling ?: false)
                setAllowInvalidateSelectionsOnRendererCapabilitiesChange(true)
            })
        }

        val builder = ExoPlayer.Builder(context, renderersFactory)
        if (PlayerSettingsObject.settings.value?.lowResourceMode == true) {
            builder.setLoadControl(
                DefaultLoadControl.Builder()
                    .setTargetBufferBytes(LOW_RESOURCE_BUFFER_BYTES)
                    .build()
            )
        }
        builder
            .setTrackSelector(trackSelector)
            .setAudioAttributes(audioAttributes, true)
            .setHandleAudioBecomingNoisy(true)
            .setPauseAtEndOfMediaItems(true)
            .setVideoScalingMode(C.VIDEO_SCALING_MODE_SCALE_TO_FIT)
        if (tvAssHandler != null) {
            val parsers = AssSubtitleParserFactory(tvAssHandler)
            val sources = DefaultMediaSourceFactory(dataSourceFactory, extractorsFactory.withAssMkvSupport(parsers, tvAssHandler))
                .setSubtitleParserFactory(parsers)
            builder.setMediaSourceFactory(sources).build().also(tvAssHandler::init)
        } else {
            builder.buildWithAssSupport(
                context,
                renderersFactory = renderersFactory,
                extractorsFactory = extractorsFactory,
                dataSourceFactory = dataSourceFactory,
                renderType = AssRenderType.CUES
            )
        }
    }

    val tvSubtitleOffset = remember(exoPlayer, isTvDevice) {
        if (isTvDevice) TvSubtitleOffset(exoPlayer) else null
    }
    DisposableEffect(tvSubtitleOffset) {
        RemoteTrackChannel.timing = tvSubtitleOffset
        tvSubtitleOffset?.attach()
        onDispose {
            if (RemoteTrackChannel.timing === tvSubtitleOffset) RemoteTrackChannel.timing = null
            tvSubtitleOffset?.detach()
        }
    }

    val diagnostics = rememberPlaybackDiagnostics(exoPlayer)
    val pressure = remember(exoPlayer, isTvDevice) { if (isTvDevice) TvPlaybackPerformance() else null }
    val tools = remember(exoPlayer, isTvDevice) { if (isTvDevice) TvPlaybackTools(context, exoPlayer) else null }
    val ambientTopBottom by RemoteTrackChannel.topBottom.collectAsState()
    var performance by remember(exoPlayer) { mutableStateOf(TvPerformanceSample()) }

    fun updatePlaybackState(): Boolean {
        val state = PlaybackState(
            position = exoPlayer.currentPosition,
            buffered = exoPlayer.bufferedPosition,
            duration = exoPlayer.duration,
            playing = exoPlayer.isPlaying,
            playWhenReady = exoPlayer.playWhenReady,
            buffering = exoPlayer.playbackState == Player.STATE_BUFFERING,
            completed = exoPlayer.playbackState == Player.STATE_ENDED,
            failed = exoPlayer.playbackState == Player.STATE_IDLE
        )
        videoHost.setPlaybackState(state)
        diagnostics?.tick(exoPlayer)
        if (pressure != null && tools?.pass == null) {
            performance = pressure.tick(exoPlayer)
            val settings = PlayerSettingsObject.settings.value
            tools?.observe(performance, settings?.performancePriority != true &&
                (settings?.ambientIntensity ?: 0.0) > 0 && (settings?.ambientSpread ?: 0.0) > 0)
        }
        return PlaybackPulse.needsTicks(state.playing, state.buffering, state.playWhenReady == true)
    }

    val activity = LocalActivity.current

    DisposableEffect(exoPlayer, isTvDevice) {
        val listener = if (isTvDevice) object : AnalyticsListener {
            override fun onVideoInputFormatChanged(
                eventTime: AnalyticsListener.EventTime,
                format: Format,
                decoderReuseEvaluation: DecoderReuseEvaluation?,
            ) {
                tvPlaybackOutput = tvPlaybackOutput?.copy(format = format)
            }

            override fun onVideoDecoderInitialized(
                eventTime: AnalyticsListener.EventTime,
                decoderName: String,
                initializedTimestampMs: Long,
                initializationDurationMs: Long,
            ) {
                tvPlaybackOutput = tvPlaybackOutput?.copy(decoderName = decoderName)
                pressure?.interrupt()
            }

            override fun onVideoDecoderReleased(eventTime: AnalyticsListener.EventTime, decoderName: String) {
                if (tvPlaybackOutput?.decoderName == decoderName) {
                    tvPlaybackOutput = tvPlaybackOutput?.copy(decoderName = null)
                }
            }

            override fun onVideoDisabled(eventTime: AnalyticsListener.EventTime, decoderCounters: DecoderCounters) {
                tvPlaybackOutput = TvPlaybackOutput()
                pressure?.interrupt()
            }
        } else null
        listener?.let(exoPlayer::addAnalyticsListener)
        onDispose { listener?.let(exoPlayer::removeAnalyticsListener) }
    }

    DisposableEffect(exoPlayer) {
        val handler = Handler(Looper.getMainLooper())
        val pulse = PlaybackPulse(
            schedule = { handler.postDelayed(it, 1.seconds.inWholeMilliseconds) },
            cancel = { handler.removeCallbacks(it) },
            publish = ::updatePlaybackState,
        )
        val listener = object : Player.Listener {
            override fun onIsPlayingChanged(isPlaying: Boolean) {
                activity?.window?.let {
                    if (isPlaying) {
                        it.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                    } else {
                        it.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                    }
                }
                super.onIsPlayingChanged(isPlaying)
            }

            override fun onEvents(player: Player, events: Player.Events) {
                super.onEvents(player, events)
                if (events.contains(Player.EVENT_MEDIA_ITEM_TRANSITION)) {
                    pressure?.reset()
                    tools?.reset()
                }
                if (events.contains(Player.EVENT_POSITION_DISCONTINUITY)) pressure?.interrupt()
                if (events.containsAny(
                        Player.EVENT_PLAYBACK_STATE_CHANGED,
                        Player.EVENT_POSITION_DISCONTINUITY,
                        Player.EVENT_IS_PLAYING_CHANGED,
                        Player.EVENT_PLAY_WHEN_READY_CHANGED,
                        Player.EVENT_IS_LOADING_CHANGED,
                        Player.EVENT_TIMELINE_CHANGED,
                        Player.EVENT_MEDIA_ITEM_TRANSITION,
                    )
                ) {
                    pulse.stateChanged()
                }
            }

            override fun onTracksChanged(tracks: Tracks) {
                super.onTracksChanged(tracks)
                val subTracks = exoPlayer.getSubtitleTracks()
                val audioTracks = exoPlayer.getAudioTracks()
                VideoPlayerObject.exoSubTracks.value = subTracks

                val subsInitialized = VideoPlayerObject.implementation.subsInitialized

                if (subTracks.isEmpty() && audioTracks.isEmpty()) return

                if (!subsInitialized) {
                    VideoPlayerObject.implementation.subsInitialized = true
                    val playbackData = VideoPlayerObject.implementation.playbackData.value
                    val mediaItem = exoPlayer.currentMediaItem
                    Handler(Looper.getMainLooper()).postDelayed(delayInMillis = 1.seconds.inWholeMilliseconds) {
                        if (exoPlayer.currentMediaItem != mediaItem ||
                            VideoPlayerObject.implementation.playbackData.value !== playbackData) return@postDelayed
                        playbackData?.let {
                            exoPlayer.properlySetSubAndAudioTracks(it)
                        }
                        VideoPlayerObject.exoAudioTracks.value = audioTracks
                    }
                }

            }
        }
        exoPlayer.addListener(listener)
        pulse.stateChanged()
        onDispose {
            pulse.dispose()
            exoPlayer.removeListener(listener)
        }
    }

    DisposableEffect(Unit) {
        VideoPlayerObject.implementation.init(exoPlayer)
        onDispose {
            videoHost.videoPlayerControls?.onStop(callback = {})
            VideoPlayerObject.implementation.playbackData.value = null
            VideoPlayerObject.tvGuide.value = null
            VideoPlayerObject.implementation.init(null)
            exoPlayer.release()
            tvAssHandler?.release()
        }
    }

    val acceptedOrientations by PlayerSettingsObject.acceptedOrientations.collectAsState(emptyList())
    val fillScreen by PlayerSettingsObject.fillScreen.collectAsState(false)
    val videoFit by PlayerSettingsObject.videoFit.collectAsState(AspectRatioFrameLayout.RESIZE_MODE_FIT)

    val isTVPlayback by VideoPlayerObject.implementation.isTVMode.collectAsState(false)
    val nativeSubtitleSettings by PlayerSettingsObject.subtitleSettings.collectAsState(null)
    val ambientAppearance = PlayerSettingsObject.ambientAppearance.collectAsState(null)
    val playerSettings by PlayerSettingsObject.settings.collectAsState()

    @Composable
    fun createPlayer(showControls: Boolean) {
        AndroidView(
            modifier = Modifier
                .fillMaxSize()
                .background(color = Color.Black)
                .conditional(!fillScreen) {
                    displayCutoutPadding()
                },
            factory = {
                (if (leanBackEnabled(it)) TvAmbientPlayerView(it) else PlayerView(it)).apply {
                    player = exoPlayer
                    useController = false
                    resizeMode = videoFit
                    layoutParams = ViewGroup.LayoutParams(
                        ViewGroup.LayoutParams.MATCH_PARENT,
                        ViewGroup.LayoutParams.MATCH_PARENT,
                    )
                    keepScreenOn = false
                    if (this is TvAmbientPlayerView && tvAssHandler != null && tvSubtitleOffset != null) {
                        installSubtitleTiming(exoPlayer, tvAssHandler, tvSubtitleOffset)
                        applyShiftedSubtitleStyle(null)
                    }
                    subtitleView?.applyJmsSubtitleStyle(null)
                }
            },
            update = { view ->
                if (view.resizeMode != videoFit) view.resizeMode = videoFit
                val ambient = ambientAppearance.value
                if (view is TvAmbientPlayerView) {
                    val work = adaptedAmbient(performance.work, tools?.warmStart == true,
                        playerSettings?.performancePriority == true, tools?.pass)
                    view.setAmbient(ambient?.first, ambient?.second, work, ambientTopBottom)
                    view.suppressSubtitleRendering(tools?.pass == TvPass.WITHOUT_CAPTIONS)
                }
                nativeSubtitleSettings?.let { subtitleSettings ->
                    view.subtitleView?.applyJmsSubtitleStyle(subtitleSettings)
                    (view as? TvAmbientPlayerView)?.applyShiftedSubtitleStyle(subtitleSettings)
                }
            },
        )
        if (showControls)
            CompositionLocalProvider(
                LocalPlayer provides exoPlayer,
                LocalTvPlaybackOutput provides tvPlaybackOutput,
                LocalTvPerformance provides performance,
                LocalTvTools provides tools,
                LocalTvSubtitleOffset provides tvSubtitleOffset,
            ) {
                controls(exoPlayer)
            }
    }

    AllowedOrientations(
        acceptedOrientations
    ) {
        when (isTVPlayback) {
            true -> GuideOverlay(
                modifier = Modifier.fillMaxSize(),
                overlay = {
                    createPlayer(showControls = it)
                }
            )

            false -> NextUpOverlay(
                modifier = Modifier
                    .fillMaxSize(),
                overlay = {
                    createPlayer(showControls = it)
                },
            )
        }
    }
}
