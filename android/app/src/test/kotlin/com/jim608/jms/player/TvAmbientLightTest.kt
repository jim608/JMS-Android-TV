package com.jim608.jms.player

import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class TvAmbientLightTest {
    private val colorCount = AmbientEdge.entries.size * AMBIENT_EDGE_SEGMENTS

    @Test
    fun oneEmptySampleKeepsTheLightAndSustainedBlackStillFades() {
        val palette = TvAmbientPalette()
        val lit = IntArray(colorCount) { 0x805030 }
        val dark = IntArray(colorCount)
        assertTrue(palette.setTarget(lit, 0))
        assertFalse(palette.setTarget(dark, 300))
        assertArrayEquals(lit, palette.frame(600))
        assertFalse(palette.setTarget(lit, 600))
        assertFalse(palette.setTarget(dark, 900))
        assertTrue(palette.setTarget(dark, 1200))
        assertArrayEquals(dark, palette.frame(1500))
        palette.clear()
        assertTrue(palette.setTarget(dark, 1800))
        assertArrayEquals(dark, palette.frame(1800))
    }

    @Test
    fun aNewPaletteFadesThroughIntermediateColorsAndRetargetsFromTheDisplayedColor() {
        val palette = TvAmbientPalette()
        val red = IntArray(colorCount).apply {
            this[0] = 0xff0000
            this[lastIndex] = 0x0000ff
        }
        val blue = IntArray(colorCount).apply { this[0] = 0x0000ff }
        val green = IntArray(colorCount).apply { this[0] = 0x00ff00 }
        assertNull(palette.frame(0))
        assertTrue(palette.setTarget(red, 0))
        assertEquals(0xff0000, palette.frame(0)!![0])
        assertFalse(palette.isFading)

        assertTrue(palette.setTarget(blue, 300))
        assertTrue(palette.isFading)
        assertEquals(0xec0013, palette.frame(350)!![0])
        assertEquals(0x800080, palette.frame(450)!![0])
        assertEquals(0x000080, palette.frame(450)!!.last())
        assertFalse(palette.setTarget(blue, 455))
        assertTrue(palette.setTarget(green, 460))
        assertEquals(0x800080, palette.frame(460)!![0])
        val beforeNextSample = palette.frame(700)!![0]
        assertNotEquals(beforeNextSample, palette.frame(730)!![0])
        assertTrue(palette.isFading)
        assertEquals(0x00ff00, palette.frame(760)!![0])
        assertFalse(palette.isFading)
    }

    @Test
    fun pausingAColorFadeHoldsTheLastDrawnColorUntilTheNextSample() {
        val palette = TvAmbientPalette()
        val black = IntArray(colorCount)
        val white = IntArray(colorCount) { 0xffffff }
        palette.setTarget(black, 0)
        palette.setTarget(white, 300)
        val displayed = palette.frame(420)!!.copyOf()

        palette.freeze()
        assertFalse(palette.isFading)
        assertArrayEquals(displayed, palette.frame(900))
        palette.setTarget(white, 900)
        assertArrayEquals(displayed, palette.frame(900))
        assertArrayEquals(white, palette.frame(1200))
        palette.clear()
        assertNull(palette.frame(1250))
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
    fun eachGutterKeepsTheColorsAlongItsOwnVideoEdge() {
        val size = 16
        val red = 0xff0000
        val green = 0x00ff00
        val blue = 0x0000ff
        val sample = IntArray(size * size) { pixel ->
            val x = pixel % size
            val y = pixel / size
            when {
                y < 4 -> if (x < size / 2) red else blue
                y >= size - 4 -> if (x < size / 2) blue else red
                else -> green
            }
        }
        val colors = ambientEdgeColors(sample, size, size)
        val segments = colors.size / AmbientEdge.entries.size
        assertTrue(segments > 1)
        fun checkEdge(edge: AmbientEdge, start: Int, end: Int) {
            val offset = edge.ordinal * segments
            assertEquals(start, colors[offset])
            assertEquals(end, colors[offset + segments - 1])
        }
        checkEdge(AmbientEdge.TOP, red, blue)
        checkEdge(AmbientEdge.BOTTOM, blue, red)
        checkEdge(AmbientEdge.LEFT, red, blue)
        checkEdge(AmbientEdge.RIGHT, blue, red)
    }

    @Test
    fun stripPreservesLocalColorsAndFadesToTransparentAwayFromVideo() {
        val red = 0xff0000
        val blue = 0x0000ff
        val colors = IntArray(AMBIENT_EDGE_SEGMENTS) { if (it < AMBIENT_EDGE_SEGMENTS / 2) red else blue }
        val pixels = IntArray(AMBIENT_EDGE_SEGMENTS * AMBIENT_FADE_STEPS)
        val lastRow = (AMBIENT_FADE_STEPS - 1) * AMBIENT_EDGE_SEGMENTS
        writeAmbientStrip(AmbientEdge.TOP, colors, pixels)
        assertEquals(red, pixels.first())
        assertEquals(0xff000000.toInt() or red, pixels[lastRow])
        assertEquals(0xff000000.toInt() or blue, pixels.last())

        writeAmbientStrip(AmbientEdge.RIGHT, colors, pixels)
        assertEquals(0xff000000.toInt() or red, pixels.first())
        assertEquals(0xff000000.toInt() or blue, pixels[(AMBIENT_EDGE_SEGMENTS - 1) * AMBIENT_FADE_STEPS])
        assertEquals(blue, pixels.last())
    }
}
