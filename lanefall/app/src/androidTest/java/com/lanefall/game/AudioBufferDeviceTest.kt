package com.lanefall.game

import android.media.AudioAttributes
import android.media.AudioFormat
import android.media.AudioTrack
import androidx.test.ext.junit.runners.AndroidJUnit4
import com.lanefall.game.audio.trackBufferBytes
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Assert.fail
import org.junit.Test
import org.junit.runner.RunWith

/**
 * Version 1.0.0 asked for an AudioTrack buffer of `sampleRate * 4 / 8` bytes
 * whenever that beat twice the device minimum. At 44.1 kHz that is 22050
 * bytes, not a whole number of 4-byte stereo frames, and Android refuses it
 * with "Invalid audio buffer size." This checks both sides on a real device.
 */
@RunWith(AndroidJUnit4::class)
class AudioBufferDeviceTest {
    private fun build(sr: Int, bytes: Int): AudioTrack =
        AudioTrack.Builder()
            .setAudioAttributes(
                AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_GAME)
                    .setContentType(AudioAttributes.CONTENT_TYPE_MUSIC)
                    .build(),
            )
            .setAudioFormat(
                AudioFormat.Builder()
                    .setSampleRate(sr)
                    .setChannelMask(AudioFormat.CHANNEL_OUT_STEREO)
                    .setEncoding(AudioFormat.ENCODING_PCM_16BIT)
                    .build(),
            )
            .setBufferSizeInBytes(bytes)
            .setTransferMode(AudioTrack.MODE_STREAM)
            .build()

    @Test
    fun oldSizeIsRejectedLikeOnThePhone() {
        try {
            build(44100, 44100 * 4 / 8).release()
            fail("22050 bytes should be refused")
        } catch (e: UnsupportedOperationException) {
            // AudioTrack.Builder wraps the size check's IllegalArgumentException.
            assertEquals("Invalid audio buffer size.", e.message)
        }
    }

    @Test
    fun newSizesOpenAtCommonRates() {
        for (sr in intArrayOf(8000, 11025, 22050, 32000, 44100, 48000, 88200, 96000)) {
            val minBuf = AudioTrack.getMinBufferSize(sr, AudioFormat.CHANNEL_OUT_STEREO, AudioFormat.ENCODING_PCM_16BIT)
            // Phones with small minimums used to hit the bad size; try those too.
            for (m in intArrayOf(minBuf, 1764, 3528, 3840)) {
                val t = build(sr, trackBufferBytes(m, sr))
                assertTrue("$sr Hz, min $m", t.state == AudioTrack.STATE_INITIALIZED)
                t.release()
            }
        }
    }
}
