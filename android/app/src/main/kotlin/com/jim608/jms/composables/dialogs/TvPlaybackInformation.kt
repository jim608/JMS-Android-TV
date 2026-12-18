package com.jim608.jms.composables.dialogs

import PlaybackType
import androidx.annotation.OptIn
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import androidx.media3.common.util.UnstableApi
import androidx.media3.exoplayer.ExoPlayer
import kotlinx.coroutines.delay
import com.jim608.jms.R
import com.jim608.jms.objects.VideoPlayerObject
import com.jim608.jms.objects.PlayerSettingsObject
import com.jim608.jms.player.LocalTvPerformance
import com.jim608.jms.player.TvAmbientWork
import com.jim608.jms.player.TvPlaybackHint
import com.jim608.jms.player.LocalTvPlaybackOutput
import com.jim608.jms.player.tvVideoBitrateLabel
import com.jim608.jms.player.tvVideoFormatLabel
import com.jim608.jms.player.tvVideoPeakBitrate
import com.jim608.jms.player.softwareVideoHint

@OptIn(UnstableApi::class)
@Composable
internal fun TvPlaybackInformation(player: ExoPlayer, onDismiss: () -> Unit) {
    val output = LocalTvPlaybackOutput.current
    val performance = LocalTvPerformance.current
    val settings by PlayerSettingsObject.settings.collectAsState()
    val ambient = (settings?.ambientIntensity ?: 0.0) > 0 && (settings?.ambientSpread ?: 0.0) > 0
    val playback by VideoPlayerObject.implementation.playbackData.collectAsState()
    var bufferedMs by remember(player) { mutableLongStateOf(player.totalBufferedDuration) }
    var dropped by remember(player) { mutableStateOf<Int?>(null) }
    val closeFocus = remember { FocusRequester() }

    LaunchedEffect(player) {
        while (true) {
            bufferedMs = player.totalBufferedDuration
            dropped = player.videoDecoderCounters?.let { counters ->
                counters.ensureUpdated()
                counters.droppedBufferCount
            }
            delay(1_000)
        }
    }

    val unknown = stringResource(R.string.jms_tv_output_unknown)
    val method = when (playback?.mediaInfo?.playbackType) {
        PlaybackType.DIRECT -> stringResource(R.string.jms_tv_output_direct)
        PlaybackType.TRANSCODED -> stringResource(R.string.jms_tv_output_transcoded)
        PlaybackType.OFFLINE -> stringResource(R.string.jms_tv_output_offline)
        PlaybackType.TV -> stringResource(R.string.jms_tv_output_live)
        null -> unknown
    }
    val sourceTag = playback?.mediaInfo?.videoInformation?.trim().orEmpty()
    val sourceWidth = playback?.videoWidth ?: 0
    val sourceHeight = playback?.videoHeight ?: 0
    val source = listOfNotNull(
        playback?.mediaInfo?.sourceVideoCodec?.trim()?.uppercase()?.ifEmpty { null },
        sourceTag.ifEmpty { null },
        "${sourceWidth}×${sourceHeight}".takeIf { sourceWidth > 0 && sourceHeight > 0 },
    ).joinToString(" · ").ifEmpty { unknown }
    val sourceBitrate = tvVideoBitrateLabel(playback?.mediaInfo?.sourceVideoBitrate) ?: unknown
    val format = output?.format
    val decodedBitrate = tvVideoBitrateLabel(format?.averageBitrate?.toLong()) ?: unknown
    val buffer = if (bufferedMs >= 0) {
        stringResource(R.string.jms_tv_output_buffer_seconds, bufferedMs / 1000.0)
    } else unknown

    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(stringResource(R.string.jms_tv_playback_information)) },
        text = {
            Column(
                modifier = Modifier.verticalScroll(rememberScrollState()),
                verticalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                val hint = when (performance.hint) {
                    TvPlaybackHint.WAITING -> stringResource(R.string.jms_performance_waiting)
                    TvPlaybackHint.STABLE -> stringResource(R.string.jms_performance_stable)
                    TvPlaybackHint.BUFFERING -> stringResource(R.string.jms_performance_buffering)
                    TvPlaybackHint.NETWORK -> stringResource(R.string.jms_performance_network)
                    TvPlaybackHint.TRANSCODE -> stringResource(R.string.jms_performance_transcode)
                    TvPlaybackHint.DROPS -> stringResource(R.string.jms_performance_drops, performance.dropped)
                }
                Text(hint, style = MaterialTheme.typography.bodyMedium)
                if (performance.ass) Text(stringResource(R.string.jms_performance_ass))
                if (softwareVideoHint(output?.decoderName, performance.hint)) {
                    Text(stringResource(R.string.jms_tv_sw_hint))
                }
                if (ambient) {
                    when {
                        settings?.performancePriority == true -> Text(stringResource(R.string.jms_performance_priority))
                        performance.work == TvAmbientWork.SUSPENDED -> Text(stringResource(R.string.jms_performance_paused))
                        performance.work == TvAmbientWork.REDUCED -> Text(stringResource(R.string.jms_performance_reduced))
                        performance.hint == TvPlaybackHint.DROPS -> Text(stringResource(R.string.jms_performance_compare))
                    }
                }
                TvPlaybackToolsPanel(player, ambient && settings?.performancePriority != true &&
                    performance.work != TvAmbientWork.SUSPENDED, onDismiss)
                PlaybackValue(stringResource(R.string.jms_tv_output_method), method)
                PlaybackValue(stringResource(R.string.jms_tv_output_source), source)
                PlaybackValue(stringResource(R.string.jms_tv_output_source_bitrate), sourceBitrate)
                PlaybackValue(
                    stringResource(R.string.jms_tv_output_decoded),
                    format?.let { tvVideoFormatLabel(it, detailed = true) } ?: unknown,
                )
                PlaybackValue(stringResource(R.string.jms_tv_output_decoded_bitrate), decodedBitrate)
                format?.let { tvVideoPeakBitrate(it) }?.let { peak ->
                    PlaybackValue(stringResource(R.string.jms_tv_output_peak_bitrate), peak)
                }
                PlaybackValue(stringResource(R.string.jms_tv_output_decoder), output?.decoderName ?: unknown)
                PlaybackValue(stringResource(R.string.jms_tv_output_dropped), dropped?.toString() ?: unknown)
                PlaybackValue(stringResource(R.string.jms_tv_output_buffer), buffer)
            }
        },
        confirmButton = {
            TextButton(onClick = onDismiss, modifier = Modifier.focusRequester(closeFocus)) {
                Text(stringResource(R.string.jms_tv_output_close))
            }
            LaunchedEffect(Unit) { closeFocus.requestFocus() }
        },
    )
}

@Composable
private fun PlaybackValue(label: String, value: String) {
    Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
        Text(label, modifier = Modifier.width(104.dp), style = MaterialTheme.typography.labelLarge)
        Text(value, modifier = Modifier.weight(1f))
    }
}
