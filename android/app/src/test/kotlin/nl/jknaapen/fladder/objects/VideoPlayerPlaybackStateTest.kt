package nl.jknaapen.fladder.objects

import PlaybackState
import VideoPlayerListenerCallback
import io.flutter.plugin.common.BinaryMessenger
import java.nio.ByteBuffer
import org.junit.Assert.assertEquals
import org.junit.Test

class VideoPlayerPlaybackStateTest {
    @Test
    fun identicalSnapshotsAreSkippedButChangesAndNewListenersAreReported() {
        val first = RecordingMessenger()
        val next = RecordingMessenger()
        val paused = PlaybackState(1000L, 2000L, 9000L, false, false, false, false, false)
        try {
            VideoPlayerObject.videoPlayerListener = VideoPlayerListenerCallback(first)
            VideoPlayerObject.setPlaybackState(paused)
            VideoPlayerObject.setPlaybackState(paused.copy())
            assertEquals(1, first.messages)

            val resuming = paused.copy(playWhenReady = true)
            VideoPlayerObject.setPlaybackState(resuming)
            assertEquals(2, first.messages)

            VideoPlayerObject.videoPlayerListener = VideoPlayerListenerCallback(next)
            VideoPlayerObject.setPlaybackState(resuming)
            assertEquals(1, next.messages)
        } finally {
            VideoPlayerObject.videoPlayerListener = null
        }
    }

    private class RecordingMessenger : BinaryMessenger {
        var messages = 0

        override fun send(channel: String, message: ByteBuffer?) {
            messages++
        }

        override fun send(channel: String, message: ByteBuffer?, callback: BinaryMessenger.BinaryReply?) {
            messages++
        }

        override fun setMessageHandler(channel: String, handler: BinaryMessenger.BinaryMessageHandler?) = Unit
    }
}
