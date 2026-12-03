package nl.jknaapen.fladder.player

import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class TvAmbientLightTest {
    @Test
    fun aNewPaletteFadesThroughIntermediateColorsAndRetargetsFromTheDisplayedColor() {
        val palette = TvAmbientPalette()
        val red = intArrayOf(0xff0000, 0, 0, 0)
        val blue = intArrayOf(0x0000ff, 0, 0, 0)
        val green = intArrayOf(0x00ff00, 0, 0, 0)
        assertNull(palette.frame(0))
        assertTrue(palette.setTarget(red, 0))
        assertEquals(0xff0000, palette.frame(0)!![0])
        assertFalse(palette.isFading)

        assertTrue(palette.setTarget(blue, 300))
        assertTrue(palette.isFading)
        assertEquals(0xc0003f, palette.frame(360)!![0])
        assertEquals(0x80007f, palette.frame(420)!![0])
        assertFalse(palette.setTarget(blue, 425))
        assertTrue(palette.setTarget(green, 430))
        assertEquals(0x80007f, palette.frame(430)!![0])
        assertEquals(0x00ff00, palette.frame(670)!![0])
        assertFalse(palette.isFading)
    }

    @Test
    fun pausingAColorFadeHoldsTheLastDrawnColorUntilTheNextSample() {
        val palette = TvAmbientPalette()
        val black = IntArray(4)
        val white = IntArray(4) { 0xffffff }
        palette.setTarget(black, 0)
        palette.setTarget(white, 300)
        val displayed = palette.frame(420)!!.copyOf()

        palette.freeze()
        assertFalse(palette.isFading)
        assertArrayEquals(displayed, palette.frame(900))
        palette.setTarget(white, 900)
        assertArrayEquals(displayed, palette.frame(900))
        assertArrayEquals(white, palette.frame(1140))
        palette.clear()
        assertNull(palette.frame(1200))
    }

    @Test
    fun capturesFollowMovingPlaybackWithAtMostOneCheckEvery300Milliseconds() {
        val clock = TvAmbientCaptureClock()
        assertTrue(clock.beginSample(now = 0, position = 1_000))
        assertFalse(clock.beginSample(now = 299, position = 1_299))
        assertEquals(1L, clock.delayMs(now = 299))
        assertFalse(clock.beginSample(now = 300, position = 1_000))
        assertEquals(300L, clock.delayMs(now = 300))
        assertTrue(clock.beginSample(now = 600, position = 1_600))
        assertTrue(clock.beginSample(now = 900, position = 400))
    }

    @Test
    fun aSeekOrNewFrameCanResampleTheSamePositionWithoutBursting() {
        val clock = TvAmbientCaptureClock()
        assertTrue(clock.beginSample(now = 0, position = 1_000))
        clock.invalidatePosition()
        assertFalse(clock.beginSample(now = 50, position = 1_000))
        assertTrue(clock.beginSample(now = 300, position = 1_000))
    }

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
