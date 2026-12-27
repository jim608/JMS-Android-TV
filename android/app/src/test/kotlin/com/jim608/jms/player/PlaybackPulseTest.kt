package com.jim608.jms.player

import org.junit.Assert.*
import org.junit.Test

class PlaybackPulseTest {
    private val scheduled = mutableListOf<Runnable>()
    private var ticking = false
    private var reports = 0
    private val pulse = PlaybackPulse({ scheduled.add(it) }, { scheduled.remove(it) }) {
        reports++
        ticking
    }

    private fun advance(seconds: Int) {
        repeat(seconds) { scheduled.removeFirstOrNull()?.run() }
    }

    @Test fun pausesEliminatePeriodicWorkButSeekEventsStillReport() {
        ticking = true
        pulse.stateChanged()
        advance(120)
        assertEquals(121, reports)
        ticking = false
        val last = scheduled.single()
        pulse.stateChanged()
        assertTrue(scheduled.isEmpty())
        last.run()
        advance(1800)
        assertEquals(122, reports)
        pulse.stateChanged()
        assertEquals(123, reports)
        assertTrue(scheduled.isEmpty())
        ticking = true
        pulse.stateChanged()
        advance(60)
        assertEquals(184, reports)
    }

    @Test fun onlyActivePlaybackOrPlayIntentWhileBufferingKeepsTheClock() {
        for (playing in listOf(true, false)) {
            for (buffering in listOf(true, false)) {
                for (intent in listOf(true, false)) {
                    assertEquals(playing || (intent && buffering), PlaybackPulse.needsTicks(playing, buffering, intent))
                }
            }
        }
    }

    @Test fun repeatedEventsDoNotMultiplyTimersAndDisposalIsFinal() {
        ticking = true
        repeat(250) { pulse.stateChanged() }
        val pending = scheduled.single()
        advance(1)
        assertEquals(251, reports)
        assertEquals(1, scheduled.size)
        pulse.dispose()
        pulse.dispose()
        pending.run()
        pulse.stateChanged()
        advance(30)
        assertEquals(251, reports)
        assertTrue(scheduled.isEmpty())
    }

    @Test fun startupRebufferAndSeekStormsLeaveOneClockForDiagnosticsAndPerformance() {
        fun onPlayerEvent(playing: Boolean, buffering: Boolean, intent: Boolean) {
            ticking = PlaybackPulse.needsTicks(playing, buffering, intent)
            pulse.stateChanged()
        }

        onPlayerEvent(false, true, true)
        advance(5) // Startup stall detector still gets its five-second window.
        assertEquals(6, reports)
        onPlayerEvent(true, false, true)
        repeat(100) { onPlayerEvent(true, false, true) }
        assertEquals(1, scheduled.size)
        advance(6) // Two full three-second pressure windows.
        assertEquals(113, reports)
        onPlayerEvent(false, true, true)
        advance(2) // A rebuffer needs two more samples.
        assertEquals(116, reports)
        onPlayerEvent(false, true, false)
        assertTrue(scheduled.isEmpty())
        repeat(20) { onPlayerEvent(false, false, false) }
        advance(300)
        assertEquals(137, reports)
        assertTrue(scheduled.isEmpty())
    }
}
