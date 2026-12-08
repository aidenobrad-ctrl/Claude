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

/**
 * Plays each fixture through the game's real music player, the path that
 * failed with "Invalid audio buffer size" in 1.0.0, and checks the song clock
 * moves with no error. The WAV is 22.05 kHz, the FLAC 48 kHz.
 */
@RunWith(AndroidJUnit4::class)
class AudioPlaybackDeviceTest {
    private val inst = InstrumentationRegistry.getInstrumentation()

    private fun plays(name: String) {
        val file = File(inst.targetContext.cacheDir, "play-$name")
        inst.context.assets.open("formats/$name").use { i -> file.outputStream().use { i.copyTo(it) } }
        val player = AudioPlayer { start -> DecoderStream(file.path, start) }
        try {
            player.playFrom(0.5)
            // Give a slow emulator up to 20 s to open the decoder and start sound.
            val deadline = System.nanoTime() + 20_000_000_000L
            while (!player.isPlaying && player.lastError == null && System.nanoTime() < deadline) Thread.sleep(50)
            assertNull("$name: ${player.lastError}", player.lastError)
            assertTrue("$name did not start", player.isPlaying)
            val t0 = player.songTime(System.nanoTime())
            repeat(30) { Thread.sleep(50); player.sync(System.nanoTime()) }
            val t1 = player.songTime(System.nanoTime())
            assertNull("$name: ${player.lastError}", player.lastError)
            assertTrue("$name clock moved ${t1 - t0}", t1 - t0 > 0.8 && t0 >= 0.4)
        } finally {
            player.release()
        }
    }

    @Test fun wavPlays() = plays("beat.wav")
    @Test fun mp3Plays() = plays("beat.mp3")
    @Test fun oggPlays() = plays("beat.ogg")
    @Test fun m4aPlays() = plays("beat.m4a")
    @Test fun flacPlays() = plays("beat.flac")
}
