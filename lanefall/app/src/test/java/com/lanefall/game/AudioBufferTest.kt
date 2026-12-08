package com.lanefall.game

import com.lanefall.game.audio.trackBufferBytes
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * AudioTrack throws "Invalid audio buffer size" for any size that isn't a whole
 * number of frames. A phone whose minimum buffer is small used to get
 * 44100 * 4 / 8 = 22050 bytes, which isn't a multiple of 4.
 */
class AudioBufferTest {
    @Test fun alwaysWholeStereoFrames() {
        val rates = listOf(8000, 11025, 16000, 22050, 32000, 44100, 48000, 88200, 96000, 192000)
        val mins = listOf(-2, -1, 0, 1, 3, 1000, 3528, 3529, 7056, 15376, 22050, 32768)
        for (sr in rates) for (m in mins) {
            val b = trackBufferBytes(m, sr)
            assertEquals("rate $sr min $m gave $b", 0, b % 4)
            assertTrue("rate $sr min $m gave $b", b >= 4)
            if (m > 0) assertTrue("below twice the minimum", b >= m * 2)
            assertTrue("under 1/8 s", b >= sr * 4 / 8)
        }
    }

    @Test fun phoneWithSmallMinimum() {
        // The case that failed: 44.1 kHz with a low-latency device minimum.
        assertEquals(22052, trackBufferBytes(3528, 44100))
    }
}
