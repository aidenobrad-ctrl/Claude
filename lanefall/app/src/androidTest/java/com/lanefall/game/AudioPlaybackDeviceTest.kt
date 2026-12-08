package com.lanefall.game

import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import com.lanefall.game.audio.AudioPlayer
import com.lanefall.game.audio.DecoderStream
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import java.io.File
import kotlin.math.abs

/**
 * Plays each fixture through the game's real music player, the path that
 * failed with "Invalid audio buffer size" in 1.0.0. Checks that sound reaches
 * the audio device and that the song clock follows what the device has
 * played. The WAV is 22.05 kHz mono, the FLAC 48 kHz.
 *
 * It does not compare the clock with wall time: on the software emulator the
 * audio device itself runs at a third to a half of real speed (even for
 * plain silence held in memory), and the game's clock rightly follows it.
 */
@RunWith(AndroidJUnit4::class)
class AudioPlaybackDeviceTest {
    private val inst = InstrumentationRegistry.getInstrumentation()

    private fun plays(name: String, rate: Int) {
        val file = File(inst.targetContext.cacheDir, "play-$name")
        inst.context.assets.open("formats/$name").use { i -> file.outputStream().use { i.copyTo(it) } }
        val player = AudioPlayer { start -> DecoderStream(file.path, start) }
        try {
            player.playFrom(0.5)
            // Give a slow emulator up to 20 s to open the decoder and start sound.
            var deadline = System.nanoTime() + 20_000_000_000L
            while (!player.isPlaying && player.lastError == null && System.nanoTime() < deadline) Thread.sleep(50)
            assertNull("$name: ${player.lastError}", player.lastError)
            assertTrue("$name did not start", player.isPlaying)
            // Wait until the device has played half a second of the song.
            deadline = System.nanoTime() + 20_000_000_000L
            while (player.framesPlayed < rate / 2 && System.nanoTime() < deadline) {
                Thread.sleep(50)
                player.sync(System.nanoTime())
            }
            val played = player.framesPlayed
            assertNull("$name: ${player.lastError}", player.lastError)
            assertTrue("$name: the audio device played only $played frames", played >= rate / 2)
            // Let the clock settle on the device's timestamps, then compare.
            repeat(10) { Thread.sleep(50); player.sync(System.nanoTime()) }
            val now = System.nanoTime()
            val clock = player.songTime(now)
            val device = 0.5 + player.framesPlayed.toDouble() / rate
            assertTrue(
                "$name: song clock $clock s but the device is at $device s",
                abs(clock - device) < 0.4,
            )
        } finally {
            player.release()
        }
    }

    @Test fun wavPlays() = plays("beat.wav", 22050)
    @Test fun mp3Plays() = plays("beat.mp3", 44100)
    @Test fun oggPlays() = plays("beat.ogg", 44100)
    @Test fun m4aPlays() = plays("beat.m4a", 44100)
    @Test fun flacPlays() = plays("beat.flac", 48000)
}
