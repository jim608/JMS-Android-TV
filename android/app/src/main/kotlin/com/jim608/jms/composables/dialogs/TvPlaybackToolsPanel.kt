package com.jim608.jms.composables.dialogs

import androidx.annotation.OptIn
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.media3.common.util.UnstableApi
import androidx.media3.exoplayer.ExoPlayer
import com.jim608.jms.R
import com.jim608.jms.player.LocalTvTools
import com.jim608.jms.player.RemoteTrackChannel
import com.jim608.jms.player.TvPass
import com.jim608.jms.player.lowerDropPass
import java.util.Locale
import kotlinx.coroutines.launch

@Composable
private fun passLabel(pass: TvPass) = stringResource(when (pass) {
    TvPass.CURRENT -> R.string.jms_tv_baseline
    TvPass.WITHOUT_LIGHT -> R.string.jms_tv_dark
    TvPass.WITHOUT_CAPTIONS -> R.string.jms_tv_no_text
})

@OptIn(UnstableApi::class)
@Composable
internal fun TvPlaybackToolsPanel(player: ExoPlayer, light: Boolean, close: () -> Unit) {
    val tools = LocalTvTools.current ?: return
    val scope = rememberCoroutineScope()
    val topBottom by RemoteTrackChannel.topBottom.collectAsState()
    val on = stringResource(R.string.jms_tv_state_on)
    val off = stringResource(R.string.jms_tv_state_off)
    var busy by remember { mutableStateOf(false) }
    var failed by remember { mutableStateOf(false) }
    var toggleFailed by remember { mutableStateOf(false) }
    var scenes by remember { mutableStateOf(false) }
    TextButton(enabled = !busy, onClick = {
        val enabled = !topBottom
        busy = true
        scope.launch {
            try {
                toggleFailed = RemoteTrackChannel.request("setAmbientTopBottom", mapOf("enabled" to enabled)) != true
                if (!toggleFailed) RemoteTrackChannel.topBottom.value = enabled
            } finally {
                busy = false
            }
        }
    }) {
        Text(stringResource(R.string.jms_tv_bars) + " · " + if (topBottom) on else off)
    }
    if (toggleFailed) Text(stringResource(R.string.jms_tv_glow_failed))
    TextButton(enabled = !busy, onClick = tools::toggleProfile) {
        Text(stringResource(R.string.jms_tv_profile) + " · " + if (tools.rememberProfile) on else off)
    }
    Text(stringResource(R.string.jms_tv_profile_hint), style = MaterialTheme.typography.bodySmall)
    if (tools.warmStart) Text(stringResource(R.string.jms_tv_warm))
    TextButton(enabled = !busy, onClick = { scenes = true }) {
        Text(stringResource(R.string.jms_tv_scenes))
    }
    if (scenes) SceneDialog(player, { scenes = false }, close)

    TextButton(enabled = !busy, onClick = {
        busy = true
        failed = false
        scope.launch {
            try {
                failed = !tools.compare(light)
            } finally {
                busy = false
            }
        }
    }) { Text(stringResource(R.string.jms_tv_compare)) }
    tools.pass?.let { Text(stringResource(R.string.jms_tv_measuring, passLabel(it))) }
        ?: Text(stringResource(R.string.jms_tv_compare_hint), style = MaterialTheme.typography.bodySmall)
    if (failed) Text(stringResource(R.string.jms_tv_failed))
    if (tools.report.isNotEmpty()) {
        for (entry in tools.report) {
            Text(stringResource(R.string.jms_tv_result, passLabel(entry.pass), entry.drops, entry.bufferingMs))
        }
        val best = lowerDropPass(tools.report)
        Text(if (best == null) stringResource(R.string.jms_tv_inconclusive)
            else stringResource(R.string.jms_tv_compare_suggest, passLabel(best)))
    }
}

internal data class TvScene(val ms: Long, val note: String) {
    fun args() = mapOf("ms" to ms, "note" to note)
}

internal fun sceneRows(value: Any?, duration: Long): List<TvScene>? {
    val list = value as? List<*> ?: return null
    return list.asSequence().take(100).mapNotNull {
        val row = it as? Map<*, *> ?: return@mapNotNull null
        val ms = (row["ms"] as? Number)?.toLong() ?: return@mapNotNull null
        if (ms !in 0L until duration) return@mapNotNull null
        TvScene(ms, (row["note"] as? String).orEmpty().take(120))
    }.distinctBy { it.ms }.sortedBy { it.ms }.toList()
}

private fun stamp(ms: Long) = String.format(Locale.ROOT, "%d:%02d:%02d", ms / 3600000,
    ms / 60000 % 60, ms / 1000 % 60)

@OptIn(UnstableApi::class)
@Composable
private fun SceneDialog(player: ExoPlayer, dismiss: () -> Unit, closePlayerInfo: () -> Unit) {
    val scope = rememberCoroutineScope()
    val position = remember { player.currentPosition }
    val session = remember { RemoteTrackChannel.playbackId }
    var note by remember { mutableStateOf("") }
    var rows by remember { mutableStateOf(emptyList<TvScene>()) }
    var busy by remember { mutableStateOf(true) }
    var failed by remember { mutableStateOf(false) }
    var removing by remember { mutableStateOf<TvScene?>(null) }

    suspend fun refresh() {
        val result = sceneRows(RemoteTrackChannel.request("sceneList"), player.duration)
        failed = result == null
        if (result != null) rows = result
        busy = false
    }
    fun update(method: String, scene: TvScene) {
        if (busy || session != RemoteTrackChannel.playbackId) return
        busy = true
        scope.launch {
            if (RemoteTrackChannel.request(method, scene.args()) == true) {
                if (method == "sceneAdd") note = ""
                refresh()
            } else {
                failed = true
                busy = false
            }
        }
    }
    LaunchedEffect(Unit) { refresh() }
    AlertDialog(
        onDismissRequest = dismiss,
        title = { Text(stringResource(R.string.jms_tv_scenes)) },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                OutlinedTextField(value = note, onValueChange = { note = it.take(120) }, singleLine = true,
                    label = { Text(stringResource(R.string.jms_tv_note)) })
                TextButton(onClick = { update("sceneAdd", TvScene(position, note.trim())) },
                    enabled = !busy && position in 0L until player.duration && player.isCurrentMediaItemSeekable &&
                        !player.isCurrentMediaItemLive) {
                    Text(stringResource(R.string.jms_tv_save_scene, stamp(position)))
                }
                when {
                    busy -> Text(stringResource(R.string.jms_tv_loading_scenes))
                    failed -> Text(stringResource(R.string.jms_tv_scene_failed))
                    rows.isEmpty() -> Text(stringResource(R.string.jms_tv_empty_scenes))
                }
                LazyColumn(Modifier.heightIn(max = 220.dp)) {
                    items(rows, key = { it.ms }) { scene ->
                        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                            TextButton(onClick = {
                                if (session == RemoteTrackChannel.playbackId && player.isCurrentMediaItemSeekable) {
                                    player.seekTo(scene.ms)
                                    closePlayerInfo()
                                }
                            }, enabled = !busy, modifier = Modifier.weight(1f)) {
                                Text(stamp(scene.ms) + " " + scene.note, maxLines = 2, overflow = TextOverflow.Ellipsis)
                            }
                            TextButton(onClick = { removing = scene }, enabled = !busy) {
                                Text(stringResource(R.string.jms_tv_delete_scene))
                            }
                        }
                    }
                }
            }
        },
        confirmButton = {
            TextButton(onClick = dismiss) { Text(stringResource(R.string.jms_tv_output_close)) }
        },
    )
    removing?.let { scene ->
        AlertDialog(
            onDismissRequest = { removing = null },
            title = { Text(stringResource(R.string.jms_tv_scene_remove, stamp(scene.ms))) },
            confirmButton = {
                TextButton(onClick = {
                    removing = null
                    update("sceneDelete", scene)
                }) { Text(stringResource(R.string.jms_tv_delete_scene)) }
            },
            dismissButton = {
                TextButton(onClick = { removing = null }) { Text(stringResource(R.string.jms_tv_tools_cancel)) }
            },
        )
    }
}
