package nl.jknaapen.fladder.player

import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class TvAmbientLightTest {
    @Test
    fun ambientOnlySamplesWhenTheActualSurfaceLeavesVisibleGutters() {
        assertTrue(hasAmbientGutter(1920, 1080, AmbientBounds(0, 130, 1920, 950)))
        assertTrue(hasAmbientGutter(1920, 1080, AmbientBounds(240, 0, 1680, 1080)))
        assertFalse(hasAmbientGutter(1920, 1080, AmbientBounds(0, 0, 1920, 1080)))
        assertFalse(hasAmbientGutter(1920, 1080, AmbientBounds(-100, 0, 2020, 1080)))
        assertFalse(hasAmbientGutter(1920, 1080, AmbientBounds(0, 1, 1920, 1079)))
        assertFalse(hasAmbientGutter(1920, 1080, AmbientBounds(0, 0, 0, 0)))
        assertFalse(hasAmbientGutter(1920, 1080, AmbientBounds(0, 1080, 1920, 1800)))
    }

    @Test
    fun eachGutterGetsItsOwnVideoEdgeColor() {
        val red = 0xff0000
        val green = 0x00ff00
        val blue = 0x0000ff
        val sample = intArrayOf(0, red, 0, green, 0xffffff, blue, 0, blue, 0)
        assertArrayEquals(intArrayOf(0x550000, 0x000055, 0x005500, 0x000055), ambientEdgeColors(sample, 3, 3))
    }
}
