package com.jim608.jms.player

import PlaybackType
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class TvPlaybackPerformanceTest {
    private val pressure = TvPlaybackPerformance()
    private var now = 0L

    private fun sample(count: Int?, playing: Boolean = true, waiting: Boolean = false,
                       method: PlaybackType = PlaybackType.DIRECT, aheadMs: Long = 500L): TvPerformanceSample {
        now += 3000L
        return pressure.observe(now, playing, waiting, aheadMs, method, ass = true) { count }
    }

    @Test
    fun repeatedDropsReduceThenSuspendAndRestoreInSteps() {
        sample(0)
        assertEquals(TvAmbientWork.NORMAL, sample(4).work)
        val reduced = sample(7)
        assertEquals(TvAmbientWork.REDUCED, reduced.work)
        assertTrue(reduced.ass)
        assertEquals(3, reduced.dropped)
        sample(11)
        assertEquals(TvAmbientWork.SUSPENDED, sample(14).work)
        repeat(3) { assertEquals(TvAmbientWork.SUSPENDED, sample(14).work) }
        assertEquals(TvAmbientWork.REDUCED, sample(14).work)
        repeat(3) { assertEquals(TvAmbientWork.REDUCED, sample(14).work) }
        assertEquals(TvAmbientWork.NORMAL, sample(14).work)
    }

    @Test
    fun pausesAndCounterResetsDoNotJoinBursts() {
        sample(100)
        sample(110)
        sample(120, playing = false)
        sample(250)
        sample(260)
        sample(0)
        sample(10)
        sample(null)
        sample(30)
        assertEquals(TvAmbientWork.NORMAL, sample(34).work)
        assertEquals(TvAmbientWork.REDUCED, sample(37).work)
        repeat(6) { assertEquals(TvAmbientWork.REDUCED, sample(null).work) }
        pressure.reset()
        assertEquals(TvAmbientWork.NORMAL, sample(42).work)
    }

    @Test
    fun startupAndLocalBufferingNeverBlameTheNetwork() {
        repeat(2) { assertEquals(TvPlaybackHint.WAITING, sample(null, false, true).hint) }
        sample(0)
        sample(null, false, true)
        assertEquals(TvPlaybackHint.NETWORK, sample(null, false, true).hint)
        assertEquals(TvPlaybackHint.TRANSCODE, sample(null, false, true, PlaybackType.TRANSCODED).hint)
        assertEquals(TvPlaybackHint.BUFFERING, sample(null, false, true, PlaybackType.OFFLINE).hint)
        assertEquals(TvPlaybackHint.BUFFERING, sample(null, false, true, aheadMs = 4000L).hint)
    }

    @Test
    fun reducedClockKeepsBlendCadenceWhileSamplingFewerPixels() {
        val clock = TvAmbientCaptureClock()
        assertTrue(clock.beginSample(0, 0))
        assertEquals(300L, clock.delayMs(0))
        clock.reduced = true
        assertEquals(420L, clock.delayMs(0))
        assertTrue(clock.beginSample(900, 900))
        clock.reduced = false
        assertEquals(300L, clock.delayMs(900))
    }
}
