package com.jim608.jms.composables.controls

import androidx.activity.compose.BackHandler
import androidx.activity.compose.LocalActivity
import androidx.annotation.OptIn
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.focusable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.displayCutoutPadding
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeContentPadding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.wrapContentHeight
import androidx.compose.foundation.layout.wrapContentSize
import androidx.compose.foundation.layout.wrapContentWidth
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.MutableState
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.scale
import androidx.compose.foundation.focusGroup
import androidx.compose.ui.input.key.onPreviewKeyEvent
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusProperties
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.input.key.KeyEvent
import androidx.compose.ui.input.key.key
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.media3.common.util.UnstableApi
import androidx.media3.exoplayer.ExoPlayer
import io.github.rabehx.iconsax.Iconsax
import io.github.rabehx.iconsax.filled.AudioSquare
import io.github.rabehx.iconsax.filled.Backward
import io.github.rabehx.iconsax.filled.Check
import io.github.rabehx.iconsax.filled.Flash
import io.github.rabehx.iconsax.filled.Forward
import io.github.rabehx.iconsax.filled.InfoCircle
import io.github.rabehx.iconsax.filled.Pause
import io.github.rabehx.iconsax.filled.Play
import io.github.rabehx.iconsax.filled.SliderVertical
import io.github.rabehx.iconsax.filled.Subtitle
import io.github.rabehx.iconsax.outline.ArrowDown1
import io.github.rabehx.iconsax.outline.CloseSquare
import io.github.rabehx.iconsax.outline.Menu
import io.github.rabehx.iconsax.outline.More
import io.github.rabehx.iconsax.outline.Next
import io.github.rabehx.iconsax.outline.Previous
import io.github.rabehx.iconsax.outline.Speedometer
import io.github.rabehx.iconsax.outline.Subtitle
import io.github.rabehx.iconsax.outline.VolumeHigh
import io.github.rabehx.iconsax.outline.Refresh
import kotlinx.coroutines.delay
import com.jim608.jms.R
import com.jim608.jms.composables.dialogs.AudioPicker
import com.jim608.jms.composables.dialogs.ChapterSelectionSheet
import com.jim608.jms.composables.dialogs.PlaybackSpeedPicker
import com.jim608.jms.composables.dialogs.SubtitlePicker
import com.jim608.jms.composables.dialogs.TvPlaybackInformation
import com.jim608.jms.composables.shared.CurrentTime
import com.jim608.jms.objects.PlayerSettingsObject
import com.jim608.jms.objects.VideoPlayerObject
import com.jim608.jms.objects.useModernVodHud
import com.jim608.jms.utility.ImmersiveSystemBars
import com.jim608.jms.utility.defaultSelected
import com.jim608.jms.utility.keyEvent
import com.jim608.jms.utility.leanBackEnabled
import com.jim608.jms.utility.visible
import com.jim608.jms.utility.chapterTarget
import kotlin.time.Duration.Companion.seconds


@OptIn(UnstableApi::class)
@Composable
fun CustomVideoControls(
    exoPlayer: ExoPlayer,
) {
    var showControls by remember { mutableStateOf(false) }
    var skipPromptFocused by remember { mutableStateOf(false) }
    val lastInteraction = remember { mutableLongStateOf(System.currentTimeMillis()) }

    val showAudioDialog = remember { mutableStateOf(false) }
    val showSubDialog = remember { mutableStateOf(false) }
    var showChapterDialog by remember { mutableStateOf(false) }
    var showSpeedDialog by remember { mutableStateOf(false) }
    var showPlaybackInformation by remember { mutableStateOf(false) }

    val interactionSource = remember { MutableInteractionSource() }

    val isTVMode by VideoPlayerObject.implementation.isTVMode.collectAsState(false)
    val settings by PlayerSettingsObject.settings.collectAsState()
    val modernTvHud = settings.useModernVodHud(liveTv = isTVMode)

    val activity = LocalActivity.current

    val buffering by VideoPlayerObject.buffering.collectAsState(true)
    val playing by VideoPlayerObject.playing.collectAsState(false)
    val controlsPadding = if (modernTvHud) 48.dp else 32.dp

    ImmersiveSystemBars(isImmersive = !showControls)

    val bottomControlFocusRequester = remember { FocusRequester() }
    val timeline = remember { FocusRequester() }
    val hudFocus = remember { FocusRequester() }
    var returningFromDialog by remember { mutableStateOf(false) }

    fun hideControls() {
        showControls = false
        bottomControlFocusRequester.requestFocus()
    }

    BackHandler(
        enabled = true
    ) {
        if (showControls) {
            hideControls()
        } else {
            activity?.finish()
        }
    }

    // Restart the hide timer whenever `lastInteraction` changes.
    val dialogOpen = showPlaybackInformation || showSubDialog.value || showAudioDialog.value ||
        showChapterDialog || showSpeedDialog
    LaunchedEffect(lastInteraction.longValue, skipPromptFocused, dialogOpen) {
        if (dialogOpen) return@LaunchedEffect
        delay(5.seconds)
        if (!skipPromptFocused) hideControls()
    }

    fun updateLastInteraction() {
        showControls = true
        lastInteraction.longValue = System.currentTimeMillis()
    }

    LaunchedEffect(dialogOpen, modernTvHud) {
        if (!modernTvHud) return@LaunchedEffect
        if (dialogOpen) {
            returningFromDialog = true
            hudFocus.saveFocusedChild()
        } else if (returningFromDialog) {
            returningFromDialog = false
            updateLastInteraction()
            androidx.compose.runtime.withFrameNanos { }
            if (!hudFocus.restoreFocusedChild()) bottomControlFocusRequester.requestFocus()
        }
    }

    val forwardSpeed by PlayerSettingsObject.forwardSpeed.collectAsState(30.seconds)
    val backwardSpeed by PlayerSettingsObject.backwardSpeed.collectAsState(15.seconds)

    val player = VideoPlayerObject.implementation.player
    val lastSeekInteraction = remember { mutableLongStateOf(System.currentTimeMillis()) }

    var currentSkipTime by remember { mutableLongStateOf(0L) }

    // Restart the multiplier
    LaunchedEffect(lastSeekInteraction.longValue) {
        delay(1.seconds)
        if (currentSkipTime == 0L) return@LaunchedEffect
        player?.let { it.seekTo(it.currentPosition + currentSkipTime) }
        currentSkipTime = 0L
    }

    fun updateSeekInteraction() {
        lastSeekInteraction.longValue = System.currentTimeMillis()
    }

    Box(
        modifier = Modifier
            .fillMaxSize()
            .focusRequester(hudFocus)
            .focusGroup()
            .onPreviewKeyEvent { event ->
                val key = event.nativeKeyEvent
                if (!modernTvHud || dialogOpen || key.action != android.view.KeyEvent.ACTION_DOWN)
                    return@onPreviewKeyEvent false
                when (key.keyCode) {
                    android.view.KeyEvent.KEYCODE_INFO, android.view.KeyEvent.KEYCODE_MENU -> {
                        if (key.repeatCount == 0) {
                            updateLastInteraction()
                            showPlaybackInformation = true
                        }
                        true
                    }
                    android.view.KeyEvent.KEYCODE_CAPTIONS -> {
                        if (VideoPlayerObject.implementation.playbackData.value?.subtitleTracks.isNullOrEmpty())
                            return@onPreviewKeyEvent false
                        if (key.repeatCount == 0) {
                            updateLastInteraction()
                            showSubDialog.value = true
                        }
                        true
                    }
                    else -> false
                }
            }
            .focusable(enabled = false)
            .onFocusChanged { focusState ->
                if (focusState.isFocused) {
                    bottomControlFocusRequester.requestFocus()
                }
            }
            .keyEvent { keyEvent: KeyEvent ->
                when (keyEvent.key) {
                    Key.MediaStop, Key.X -> {
                        activity?.finish()
                        return@keyEvent true
                    }

                    Key.MediaPlay -> {
                        player?.play()
                        return@keyEvent true
                    }

                    Key.MediaPlayPause -> {
                        player?.let {
                            if (it.playWhenReady) {
                                it.pause()
                                updateLastInteraction()
                            } else {
                                it.play()
                            }
                        }
                        return@keyEvent true

                    }

                    Key.MediaPause, Key.P -> {
                        player?.pause()
                        updateLastInteraction()
                        return@keyEvent true
                    }

                    Key.Back, Key.Escape, Key.ButtonB, Key.Backspace -> {
                        if (showControls) {
                            hideControls()
                            return@keyEvent true
                        } else {
                            activity?.finish()
                            return@keyEvent true
                        }
                    }
                }

                if (!showControls && !isTVMode) {
                    when (keyEvent.key) {
                        Key.DirectionLeft -> {
                            currentSkipTime -= backwardSpeed.inWholeMilliseconds
                            updateSeekInteraction()
                            return@keyEvent true
                        }

                        Key.DirectionRight -> {
                            currentSkipTime += forwardSpeed.inWholeMilliseconds
                            updateSeekInteraction()
                            return@keyEvent true
                        }
                    }
                    bottomControlFocusRequester.requestFocus()
                    updateLastInteraction()
                    return@keyEvent true
                } else {
                    updateLastInteraction()
                    return@keyEvent false
                }
            }
            .clickable(
                indication = null,
                interactionSource = interactionSource,
            ) {
                showControls = !showControls
                if (showControls) lastInteraction.longValue = System.currentTimeMillis()
            },
        contentAlignment = Alignment.BottomCenter
    ) {
        Box(
            modifier = Modifier.visible(
                visible = showControls,
            )
        ) {
            Column(
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.SpaceBetween,
                modifier = Modifier
                    .fillMaxWidth()
            ) {
                if (modernTvHud) {
                    TvNowPlaying(
                        onClose = { activity?.finish() },
                        openPlaybackInformation = { showPlaybackInformation = true },
                    )
                } else Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .wrapContentHeight()
                        .background(
                            brush = Brush.linearGradient(
                                colors = listOf(
                                    Color.Black.copy(alpha = 0.90f),
                                    Color.Black.copy(alpha = 0f),
                                ),
                                start = Offset(0f, 0f),
                                end = Offset(0f, Float.POSITIVE_INFINITY)
                            ),
                        )
                        .safeContentPadding(),
                    horizontalArrangement = Arrangement.spacedBy(12.dp, alignment = Alignment.Start)
                ) {
                    Column(
                        modifier = Modifier
                            .padding(controlsPadding)
                            .weight(1f),
                    ) {
                        Row(
                            horizontalArrangement = Arrangement.SpaceBetween,
                            verticalAlignment = Alignment.CenterVertically,
                        ) {
                            val state by VideoPlayerObject.implementation.playbackData.collectAsState(
                                null
                            )
                            state?.let {
                                ItemHeader(
                                    modifier = Modifier
                                        .weight(1f),
                                    it
                                )
                            }
                            if (!leanBackEnabled(LocalContext.current)) {
                                IconButton(
                                    {
                                        activity?.finish()
                                    }
                                ) {
                                    Icon(
                                        Iconsax.Outline.CloseSquare,
                                        modifier = Modifier
                                            .size(42.dp)
                                            .focusable(false),
                                        contentDescription = "Close icon",
                                        tint = Color.White,
                                    )
                                }
                            } else {
                                CurrentTime()
                            }
                        }
                    }
                }
                Spacer(modifier = Modifier.weight(1f))
                // Progress Bar
                Column(
                    modifier = Modifier
                        .background(
                            brush = Brush.linearGradient(
                                colors = listOf(
                                    Color.Black.copy(alpha = 0f),
                                    Color.Black.copy(alpha = if (modernTvHud) 0.98f else 0.9f),
                                ),
                                start = Offset(0f, 0f),
                                end = Offset(0f, Float.POSITIVE_INFINITY)
                            ),
                        )
                        .padding(horizontal = controlsPadding)
                        .displayCutoutPadding()
                        .padding(top = if (modernTvHud) 48.dp else 8.dp, bottom = if (modernTvHud) 20.dp else controlsPadding)
                ) {
                    ProgressBar(
                        modifier = Modifier,
                        exoPlayer, bottomControlFocusRequester, ::updateLastInteraction,
                        tvTimeline = timeline.takeIf { modernTvHud },
                    )
                    if (modernTvHud) {
                        TvPlayerActions(
                            player = exoPlayer,
                            speed = exoPlayer.playbackParameters.speed,
                            onInteraction = ::updateLastInteraction,
                            openChapters = { showChapterDialog = true },
                            openSpeed = { showSpeedDialog = true },
                            openAudio = { showAudioDialog.value = true },
                            openSubtitles = { showSubDialog.value = true },
                        )
                    } else {
                        ChapterNavigation(exoPlayer, ::updateLastInteraction)
                    }
                    if (!modernTvHud) Row(
                        horizontalArrangement = Arrangement.Center,
                        verticalAlignment = Alignment.CenterVertically,
                        modifier = Modifier
                            .fillMaxWidth()
                    ) {
                        LeftButtons(
                            openChapterSelection = {
                                showChapterDialog = true
                            },
                            openPlaybackSpeedPicker = {
                                showSpeedDialog = true
                            },
                            openPlaybackInformation = {
                                showPlaybackInformation = true
                            }
                        )
                        PlaybackButtons(exoPlayer, bottomControlFocusRequester, modernTvHud) {
                            updateLastInteraction()
                        }
                        RightButtons(showAudioDialog, showSubDialog)
                    }
                }
            }
            if (modernTvHud) {
                Box(Modifier.align(Alignment.Center)) {
                    PlaybackButtons(exoPlayer, bottomControlFocusRequester, true, timeline, ::updateLastInteraction)
                }
            }
        }
        SegmentSkipOverlay(onFocused = { skipPromptFocused = it })
        SeekOverlay(value = currentSkipTime, lowResource = settings?.lowResourceMode == true)
        if (buffering && !playing) {
            CircularProgressIndicator(
                modifier = Modifier
                    .align(alignment = Alignment.Center)
                    .size(64.dp),
                strokeCap = StrokeCap.Round,
                strokeWidth = 10.dp
            )
        }
    }

    if (showAudioDialog.value) {
        AudioPicker(
            player = exoPlayer,
            onDismissRequest = {
                showAudioDialog.value = false
            }
        )
    }

    if (showPlaybackInformation) {
        TvPlaybackInformation(
            player = exoPlayer,
            onDismiss = {
                showPlaybackInformation = false
                updateLastInteraction()
            },
        )
    }

    if (showSubDialog.value) {
        SubtitlePicker(
            player = exoPlayer,
            onDismissRequest = {
                showSubDialog.value = false
            }
        )
    }

    if (showChapterDialog) {
        ChapterSelectionSheet(
            onSelected = {
                exoPlayer.seekTo(it.time)
                showChapterDialog = false
            },
            onDismiss = {
                showChapterDialog = false
            }
        )
    }

    if (showSpeedDialog) {
        PlaybackSpeedPicker(
            player = exoPlayer,
            onDismissRequest = {
                showSpeedDialog = false
            }
        )
    }
}

@Composable
private fun TvNowPlaying(onClose: () -> Unit, openPlaybackInformation: () -> Unit) {
    val data by VideoPlayerObject.implementation.playbackData.collectAsState(null)
    val item = data?.currentItem
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .background(Brush.verticalGradient(listOf(Color.Black.copy(alpha = 0.64f), Color.Transparent)))
            .displayCutoutPadding()
            .padding(horizontal = 48.dp, vertical = 20.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        CustomButton(onClick = onClose, backgroundColor = TvSurface) {
            Icon(Iconsax.Outline.ArrowDown1, stringResource(R.string.jms_tv_output_close), Modifier.size(20.dp))
        }
        Column(Modifier.weight(1f)) {
            Text(
                item?.title.orEmpty(),
                style = MaterialTheme.typography.titleLarge,
                fontWeight = FontWeight.Bold,
                color = Color.White,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
            item?.subTitle?.takeIf { it.isNotBlank() && it != item.title }?.let { subtitle ->
                Text(subtitle, style = MaterialTheme.typography.bodyMedium, color = Color.White.copy(alpha = 0.84f),
                    maxLines = 1, overflow = TextOverflow.Ellipsis)
            }
        }
        PlaybackBadges(data?.mediaInfo)
        CustomButton(onClick = openPlaybackInformation, backgroundColor = TvSurface) {
            Icon(Iconsax.Outline.More, stringResource(R.string.jms_tv_playback_information), Modifier.size(20.dp))
        }
    }
}

private val TvSurface = Color(0xC01B2026)

@Composable
private fun TvPlayerActions(
    player: ExoPlayer,
    speed: Float,
    onInteraction: () -> Unit,
    openChapters: () -> Unit,
    openSpeed: () -> Unit,
    openAudio: () -> Unit,
    openSubtitles: () -> Unit,
) {
    val chapters by VideoPlayerObject.chapters.collectAsState(emptyList())
    val audio by VideoPlayerObject.hasAudioTracks.collectAsState(false)
    val subtitles by VideoPlayerObject.hasSubtracks.collectAsState(false)
    val timestamps = remember(chapters) { chapters.orEmpty().map { it.time } }
    Row(
        modifier = Modifier.fillMaxWidth(),
        horizontalArrangement = Arrangement.spacedBy(6.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        if (timestamps.isNotEmpty()) {
            val position by VideoPlayerObject.position.collectAsState(0L)
            val duration by VideoPlayerObject.duration.collectAsState(0L)
            @Composable
            fun StepChapter(forward: Boolean) {
                val target = chapterTarget(timestamps, position, duration, forward)
                CustomButton(onClick = {
                    chapterTarget(timestamps, player.currentPosition, player.duration, forward)?.let {
                        player.seekTo(it)
                        onInteraction()
                    }
                }, enabled = target != null, backgroundColor = Color.Transparent) {
                    Icon(
                        if (forward) Iconsax.Outline.Next else Iconsax.Outline.Previous,
                        stringResource(if (forward) R.string.jms_next_chapter else R.string.jms_previous_chapter),
                        Modifier.size(18.dp),
                    )
                }
            }
            StepChapter(false)
            TvAction(Iconsax.Outline.Menu, stringResource(R.string.jms_tv_chapters), openChapters)
            StepChapter(true)
        }
        Spacer(Modifier.weight(1f))
        TvAction(Iconsax.Outline.Speedometer, "$speed×", openSpeed)
        TvAction(Iconsax.Outline.VolumeHigh, stringResource(R.string.jms_tv_audio), openAudio, audio)
        TvAction(Iconsax.Outline.Subtitle, stringResource(R.string.jms_tv_subtitles), openSubtitles, subtitles)
    }
}

@Composable
private fun TvAction(icon: ImageVector, label: String, action: () -> Unit, enabled: Boolean = true) {
    CustomButton(onClick = action, enabled = enabled, backgroundColor = Color.Transparent) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            Icon(icon, null, Modifier.size(20.dp))
            Text(label, style = MaterialTheme.typography.titleSmall, maxLines = 1, overflow = TextOverflow.Ellipsis)
        }
    }
}

@kotlin.OptIn(ExperimentalLayoutApi::class)
@Composable
private fun ChapterNavigation(player: ExoPlayer, onInteraction: () -> Unit) {
    val chapters by VideoPlayerObject.chapters.collectAsState(emptyList())
    val position by VideoPlayerObject.position.collectAsState(0L)
    val duration by VideoPlayerObject.duration.collectAsState(0L)
    val timestamps = chapters.orEmpty().map { it.time }
    if (timestamps.none { it >= 0 && it < duration }) return
    val previous = chapterTarget(timestamps, position, duration, false)
    val next = chapterTarget(timestamps, position, duration, true)
    val previousLabel = stringResource(R.string.jms_previous_chapter)
    val nextLabel = stringResource(R.string.jms_next_chapter)
    Column(horizontalAlignment = Alignment.CenterHorizontally, modifier = Modifier.fillMaxWidth()) {
        FlowRow(horizontalArrangement = Arrangement.spacedBy(12.dp, Alignment.CenterHorizontally),
            verticalArrangement = Arrangement.spacedBy(8.dp)) {
            CustomButton(
                modifier = Modifier.semantics { contentDescription = previousLabel },
                enabled = previous != null,
                shape = androidx.compose.foundation.shape.RoundedCornerShape(8.dp),
                onClick = {
                    chapterTarget(timestamps, player.currentPosition, player.duration, false)?.let {
                        player.seekTo(it)
                        onInteraction()
                    }
                },
            ) { Text("‹│ $previousLabel", style = MaterialTheme.typography.labelLarge) }
            CustomButton(
                modifier = Modifier.semantics { contentDescription = nextLabel },
                enabled = next != null,
                shape = androidx.compose.foundation.shape.RoundedCornerShape(8.dp),
                onClick = {
                    chapterTarget(timestamps, player.currentPosition, player.duration, true)?.let {
                        player.seekTo(it)
                        onInteraction()
                    }
                },
            ) { Text("$nextLabel │›", style = MaterialTheme.typography.labelLarge) }
        }
        if (leanBackEnabled(LocalContext.current)) {
            Text(stringResource(R.string.jms_chapter_controller_hint), style = MaterialTheme.typography.labelSmall)
        }
    }
}

// Control Buttons
@Composable
fun PlaybackButtons(
    player: ExoPlayer,
    bottomControlFocusRequester: FocusRequester,
    modernTvHud: Boolean = false,
    timeline: FocusRequester? = null,
    onPause: () -> Unit,
) {
    val state by VideoPlayerObject.videoPlayerState.collectAsState(null)

    val forwardSpeed by PlayerSettingsObject.forwardSpeed.collectAsState(30.seconds)
    val backwardSpeed by PlayerSettingsObject.backwardSpeed.collectAsState(15.seconds)

    val playbackData by VideoPlayerObject.implementation.playbackData.collectAsState(null)
    val nextVideo = playbackData?.nextVideo
    val previousVideo = playbackData?.previousVideo

    val isPlaying = state?.playWhenReady ?: state?.playing ?: false
    var playFocused by remember { mutableStateOf(false) }

    val isTVMode by VideoPlayerObject.implementation.isTVMode.collectAsState(false)

    Row(
        modifier = Modifier
            .padding(horizontal = 4.dp, vertical = 6.dp)
            .wrapContentWidth(),
        horizontalArrangement = Arrangement.spacedBy(
            if (modernTvHud) 20.dp else 12.dp,
            alignment = Alignment.CenterHorizontally
        ),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        if (!isTVMode) {
            if (!modernTvHud || previousVideo != null) CustomButton(
                onClick = { VideoPlayerObject.videoPlayerControls?.loadPreviousVideo {} },
                enabled = previousVideo != null,
            ) {
                Icon(
                    Iconsax.Filled.Backward,
                    contentDescription = previousVideo?.title,
                    modifier = Modifier.size(24.dp),
                )
            } else if (nextVideo != null) Spacer(Modifier.size(48.dp))
            CustomButton(
                backgroundColor = if (modernTvHud) TvSurface else Color.White.copy(alpha = 0.1f),
                onClick = {
                    player.seekTo(
                        player.currentPosition - backwardSpeed.inWholeMilliseconds
                    )
                },
            ) {
                Box(
                    modifier = Modifier
                        .wrapContentSize(),
                    contentAlignment = Alignment.Center,
                ) {
                    Icon(
                        Iconsax.Outline.Refresh,
                        modifier = Modifier.size(if (modernTvHud) 28.dp else 42.dp),
                        contentDescription = if (modernTvHud) {
                            val seconds = backwardSpeed.inWholeSeconds.toInt()
                            pluralStringResource(androidx.media3.ui.R.plurals.exo_controls_rewind_by_amount_description,
                                seconds, seconds)
                        } else "Backwards",
                    )
                    Text(
                        "-${backwardSpeed.inWholeSeconds}",
                        style = MaterialTheme.typography.bodySmall
                    )
                }
            }
        }
        CustomButton(
            modifier = Modifier
                .focusRequester(bottomControlFocusRequester)
                .focusProperties { if (timeline != null) down = timeline }
                .defaultSelected(true)
                .then(if (modernTvHud && playFocused) Modifier.border(3.dp, Color.White, CircleShape)
                    .padding(6.dp) else if (modernTvHud) Modifier.padding(6.dp) else Modifier),
            onFocused = { playFocused = it },
            enableScaledFocus = true,
            backgroundColor = if (modernTvHud) Color.White else Color.White.copy(alpha = 0.1f),
            foreGroundColor = if (modernTvHud) Color.Black else Color.White,
            onClick = {
                if (player.playWhenReady) {
                    player.pause()
                    onPause()
                } else {
                    player.play()
                }
            },
        ) {
            Icon(
                if (isPlaying) Iconsax.Filled.Pause else Iconsax.Filled.Play,
                modifier = Modifier.size(if (modernTvHud) 36.dp else 45.dp),
                contentDescription = if (modernTvHud) stringResource(if (isPlaying)
                    androidx.media3.ui.R.string.exo_controls_pause_description else androidx.media3.ui.R.string.exo_controls_play_description)
                    else if (isPlaying) "Pause" else "Play",
            )
        }
        if (!isTVMode) {
            CustomButton(
                backgroundColor = if (modernTvHud) TvSurface else Color.White.copy(alpha = 0.1f),
                onClick = {
                    player.seekTo(
                        player.currentPosition + forwardSpeed.inWholeMilliseconds
                    )
                },
            ) {
                Box(
                    modifier = Modifier
                        .wrapContentSize(),
                    contentAlignment = Alignment.Center,
                ) {
                    Icon(
                        Iconsax.Outline.Refresh,
                        contentDescription = if (modernTvHud) {
                            val seconds = forwardSpeed.inWholeSeconds.toInt()
                            pluralStringResource(androidx.media3.ui.R.plurals.exo_controls_fastforward_by_amount_description,
                                seconds, seconds)
                        } else "Forward",
                        modifier = Modifier
                            .size(if (modernTvHud) 28.dp else 42.dp)
                            .scale(scaleX = -1f, scaleY = 1f),
                    )
                    Text(
                        forwardSpeed.inWholeSeconds.toString(),
                        style = MaterialTheme.typography.bodySmall
                    )
                }
            }

            if (!modernTvHud || nextVideo != null) CustomButton(
                onClick = { VideoPlayerObject.videoPlayerControls?.loadNextVideo {} },
                enabled = nextVideo != null,
            ) {
                Icon(
                    Iconsax.Filled.Forward,
                    contentDescription = nextVideo?.title,
                    modifier = Modifier.size(24.dp),
                )
            } else if (previousVideo != null) Spacer(Modifier.size(48.dp))
        }
    }
}

@Composable
internal fun RowScope.LeftButtons(
    openChapterSelection: () -> Unit,
    openPlaybackSpeedPicker: () -> Unit,
    openPlaybackInformation: () -> Unit,
) {
    val chapters by VideoPlayerObject.chapters.collectAsState(emptyList())
    val isTVMode by VideoPlayerObject.implementation.isTVMode.collectAsState(false)


    Row(
        modifier = Modifier.weight(1f),
        horizontalArrangement = Arrangement.spacedBy(12.dp, alignment = Alignment.Start)
    ) {
        if (!isTVMode) {
            CustomButton(
                onClick = openChapterSelection,
                enabled = chapters?.isNotEmpty() == true
            ) {
                Icon(
                    Iconsax.Filled.Check,
                    contentDescription = "Show chapters",
                )
            }

            CustomButton(
                onClick = openPlaybackSpeedPicker,
                enabled = true
            ) {
                Icon(
                    Iconsax.Filled.Flash,
                    contentDescription = "Playback Speed",
                )
            }
        }
        if (leanBackEnabled(LocalContext.current)) {
            CustomButton(onClick = openPlaybackInformation) {
                Icon(
                    Iconsax.Filled.InfoCircle,
                    contentDescription = stringResource(R.string.jms_tv_playback_information),
                )
            }
        }
    }
}

@Composable
internal fun RowScope.RightButtons(
    showAudioDialog: MutableState<Boolean>,
    showSubDialog: MutableState<Boolean>
) {
    val hasSubtitles by VideoPlayerObject.hasSubtracks.collectAsState(false)
    val hasAudioTracks by VideoPlayerObject.hasAudioTracks.collectAsState(false)

    val isTVMode by VideoPlayerObject.implementation.isTVMode.collectAsState(false)

    Row(
        modifier = Modifier.weight(1f),
        horizontalArrangement = Arrangement.spacedBy(12.dp, alignment = Alignment.End)
    ) {
        if (isTVMode) {
            CustomButton(
                onClick = {
                    VideoPlayerObject.toggleGuideVisibility()
                },
            ) {
                Icon(
                    Iconsax.Filled.SliderVertical,
                    contentDescription = "TV Guide",
                )
            }
        } else {
            CustomButton(
                enabled = hasAudioTracks,
                onClick = {
                    showAudioDialog.value = true
                },
            ) {
                Icon(
                    Iconsax.Filled.AudioSquare,
                    contentDescription = "Audio Track",
                )
            }
            CustomButton(
                enabled = hasSubtitles,
                onClick = {
                    showSubDialog.value = true
                },
            ) {
                Icon(
                    Iconsax.Filled.Subtitle,
                    contentDescription = "Subtitles",
                )
            }
        }
    }
}
