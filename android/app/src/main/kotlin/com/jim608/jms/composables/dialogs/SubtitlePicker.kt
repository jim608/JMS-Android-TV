package com.jim608.jms.composables.dialogs

import PlaybackType
import androidx.annotation.OptIn
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.wrapContentWidth
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import androidx.media3.common.util.UnstableApi
import androidx.media3.exoplayer.ExoPlayer
import com.jim608.jms.R
import com.jim608.jms.objects.Localized
import com.jim608.jms.objects.Translate
import com.jim608.jms.objects.VideoPlayerObject
import com.jim608.jms.player.LocalTvSubtitleOffset
import com.jim608.jms.player.TV_SUBTITLE_OFFSET_STEP_MS
import com.jim608.jms.player.TvSubtitleOffset
import com.jim608.jms.player.TvSubtitleOffsetStatus
import com.jim608.jms.utility.clearSubtitleTrack
import com.jim608.jms.utility.findSubtitleTrack
import com.jim608.jms.utility.setInternalSubtitleTrack

@OptIn(UnstableApi::class)
@Composable
fun SubtitlePicker(
    player: ExoPlayer,
    onDismissRequest: () -> Unit,
) {
    val selectedIndex by VideoPlayerObject.currentSubtitleTrackIndex.collectAsState()
    val subTitles by VideoPlayerObject.subtitleTracks.collectAsState(emptyList())
    val internalSubTracks by VideoPlayerObject.exoSubTracks.collectAsState(emptyList())
    val playback by VideoPlayerObject.implementation.playbackData.collectAsState()
    val timing = LocalTvSubtitleOffset.current

    if (subTitles.isEmpty()) return

    val focusRequesters = remember(subTitles) {
        subTitles.associateWith { FocusRequester() }
    }

    val listState = rememberLazyListState()

    LaunchedEffect(selectedIndex, subTitles) {
        val selectedSubIndex = subTitles.indexOfFirst { it.index == selectedIndex.toLong() }

        if (selectedSubIndex in subTitles.indices) {
            listState.scrollToItem(selectedSubIndex)
            androidx.compose.runtime.withFrameNanos { }
            if (listState.layoutInfo.visibleItemsInfo.any { it.index == selectedSubIndex }) {
                focusRequesters[subTitles[selectedSubIndex]]?.requestFocus()
            }
        }
    }

    CustomModalBottomSheet(
        onDismissRequest,
        maxWidth = 600.dp,
    ) {
        Column(modifier = Modifier.padding(horizontal = 8.dp, vertical = 16.dp)) {
            timing?.let { SubtitleTimingControls(it) }
            LazyColumn(
                state = listState,
                modifier = Modifier
                    .wrapContentWidth(),
            ) {
                subTitles.forEach { serverSub ->
                    val isOffTrack = serverSub.index < 0
                    val selected = serverSub.index == selectedIndex.toLong()

                    item {
                        TrackButton(
                            modifier = Modifier
                                .fillMaxWidth()
                                .focusRequester(focusRequesters[serverSub]!!),
                            onClick = {
                                // Transcoded VOD renegotiates the HLS stream, which may still contain the prior burned caption.
                                if (playback?.mediaInfo?.playbackType == PlaybackType.TRANSCODED) {
                                    VideoPlayerObject.setSubtitleTrackIndex(serverSub.index.toInt())
                                } else if (isOffTrack || serverSub.serverRendered == true) {
                                    VideoPlayerObject.setSubtitleTrackIndex(serverSub.index.toInt())
                                    player.clearSubtitleTrack()
                                } else {
                                    val internalSubTrack = internalSubTracks.findSubtitleTrack(subTitles, serverSub.index)
                                    if (internalSubTrack != null) {
                                        VideoPlayerObject.setSubtitleTrackIndex(serverSub.index.toInt())
                                        player.setInternalSubtitleTrack(internalSubTrack)
                                    }
                                }
                                timing?.refresh()
                            },
                            selected = selected,
                        ) {
                            if (isOffTrack) {
                                Translate(Localized::off) {
                                    Text(it)
                                }
                            } else {
                                Text(
                                    text = serverSub.name,
                                )
                            }
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun SubtitleTimingControls(timing: TvSubtitleOffset) {
    val state by timing.state.collectAsState()
    if (state.selection == null) return
    Column(
        modifier = Modifier.fillMaxWidth().padding(bottom = 8.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        if (state.curve != null) Text(stringResource(R.string.jms_sync_pair_done))
        else Text(stringResource(R.string.jms_subtitle_timing_value, state.offsetMs / 1000.0))
        Row(horizontalArrangement = Arrangement.Center) {
            TrackButton(onClick = { timing.shiftOffset(-TV_SUBTITLE_OFFSET_STEP_MS) }) {
                Text(stringResource(R.string.jms_subtitle_timing_earlier))
            }
            TrackButton(onClick = { timing.setUserOffset(0) }) {
                Text(stringResource(R.string.jms_subtitle_timing_reset))
            }
            TrackButton(onClick = { timing.shiftOffset(TV_SUBTITLE_OFFSET_STEP_MS) }) {
                Text(stringResource(R.string.jms_subtitle_timing_later))
            }
        }
        if (state.selection?.timingUri != null) {
            if (state.invalidPair) Text(stringResource(R.string.jms_sync_pair_invalid))
            Row(horizontalArrangement = Arrangement.Center) {
                TrackButton(onClick = { timing.showChoices() }) {
                    Text(stringResource(R.string.jms_subtitle_align))
                }
                if (state.firstPoint != null) {
                    TrackButton(onClick = { timing.showChoices(second = true) }) {
                        Text(stringResource(R.string.jms_sync_second))
                    }
                }
            }
            val anchor = state.anchorMs
            if (anchor != null) {
                AlertDialog(
                    onDismissRequest = timing::dismissChoices,
                    title = { Text(stringResource(R.string.jms_subtitle_choose, anchor / 1000.0)) },
                    text = {
                        Column {
                            when {
                                state.status == TvSubtitleOffsetStatus.FAILED ->
                                    Text(stringResource(R.string.jms_subtitle_timing_unavailable))
                                state.choices == null -> Text(stringResource(R.string.jms_subtitle_timing_loading))
                                state.choices.isNullOrEmpty() -> Text(stringResource(R.string.jms_subtitle_no_cues))
                                else -> state.choices.orEmpty().forEach { cue ->
                                    TrackButton(onClick = { timing.align(state, cue) }) {
                                        Text(stringResource(R.string.jms_subtitle_line, (anchor - cue.startMs) / 1000.0,
                                            cue.text), maxLines = 2)
                                    }
                                }
                            }
                        }
                    },
                    confirmButton = {
                        TrackButton(onClick = timing::dismissChoices) {
                            Text(stringResource(android.R.string.cancel))
                        }
                    },
                )
            }
        }
        when (state.status) {
            TvSubtitleOffsetStatus.LOADING -> Text(stringResource(R.string.jms_subtitle_timing_loading))
            TvSubtitleOffsetStatus.FAILED -> Text(stringResource(R.string.jms_subtitle_timing_unavailable))
            TvSubtitleOffsetStatus.IDLE -> Unit
        }
    }
}
