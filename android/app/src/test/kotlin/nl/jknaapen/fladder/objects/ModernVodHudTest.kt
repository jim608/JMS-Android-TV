package nl.jknaapen.fladder.objects

import AutoNextType
import PlayerSettings
import Screensaver
import VideoPlayerFit
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Test

class ModernVodHudTest {
    @Test
    fun onlyModernTelevisionVodUsesTheNewControls() {
        val settings = PlayerSettings(
            enableTunneling = false, skipTypes = emptyMap(), skipForward = 45_000L, skipBackward = 10_000L,
            autoNextType = AutoNextType.SMART, acceptedOrientations = emptyList(), fillScreen = false,
            videoFit = VideoPlayerFit.CONTAIN, screensaver = Screensaver.DISABLED, refreshRateSwitching = false,
            lowResourceMode = false, modernTvInterface = false,
        )
        assertFalse(null.useModernVodHud(liveTv = false))
        for (modernTelevision in listOf(false, true)) {
            val received = PlayerSettings.fromList(settings.copy(modernTvInterface = modernTelevision).toList())
            assertEquals(modernTelevision, received.useModernVodHud(liveTv = false))
            assertFalse(received.useModernVodHud(liveTv = true))
            assertEquals(45_000L, received.skipForward)
            assertEquals(10_000L, received.skipBackward)
        }
    }
}
