package nl.jknaapen.fladder.objects

import AutoNextType
import PlayerSettings
import PlayerSettingsPigeon
import Screensaver
import SubtitleSettings
import androidx.compose.ui.graphics.Color
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.map
import nl.jknaapen.fladder.utility.toExoPlayerFit
import kotlin.time.DurationUnit
import kotlin.time.toDuration

// Live TV has a programme guide and its own controls, including on a television.
internal fun PlayerSettings?.useModernVodHud(liveTv: Boolean) = this?.modernTvInterface == true && !liveTv

object PlayerSettingsObject : PlayerSettingsPigeon {
    val settings: MutableStateFlow<PlayerSettings?> = MutableStateFlow(null)
    val subtitleSettings: MutableStateFlow<SubtitleSettings?> = MutableStateFlow(null)
    val skipMap = settings.map { it?.skipTypes ?: mapOf() }

    val forwardSpeed =
        settings.map {
            (it?.skipForward ?: 1L).toDuration(DurationUnit.MILLISECONDS)
        }
    val backwardSpeed = settings.map {
        (it?.skipBackward ?: 1L).toDuration(
            DurationUnit.MILLISECONDS
        )
    }

    val themeColor = settings.map { settings ->
        settings?.themeColor.let {
            if (it == null) null else Color(it)
        }
    }

    val autoNextType = settings.map { settings ->
        settings?.autoNextType ?: AutoNextType.OFF
    }

    val acceptedOrientations = settings.map { settings ->
        settings?.acceptedOrientations ?: emptyList()
    }

    val fillScreen = settings.map { settings -> settings?.fillScreen ?: false }

    val videoFit = settings.map { settings -> settings?.videoFit.toExoPlayerFit }
    val ambientAppearance = settings.map {
        val intensity = it?.ambientIntensity ?: return@map null
        val spread = it.ambientSpread ?: return@map null
        intensity to spread
    }.distinctUntilChanged()

    val screenSaver = settings.map { settings -> settings?.screensaver ?: Screensaver.LOGO }
    override fun sendPlayerSettings(playerSettings: PlayerSettings) {
        settings.value = playerSettings
    }
}
