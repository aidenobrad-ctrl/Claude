package com.lanefall.game

import android.net.Uri
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import com.lanefall.game.audio.DecoderStream
import com.lanefall.game.core.Difficulty
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import java.io.File

/**
 * Runs on a phone or emulator. Imports the same 20-second beat (120 BPM kick
 * plus a melody) saved as WAV, MP3, OGG, M4A and FLAC through the app's real
 * import path, and checks decoding, seeking, tempo and level generation.
 */
@RunWith(AndroidJUnit4::class)
class ImportFormatsTest {
    private val inst = InstrumentationRegistry.getInstrumentation()
    private val app = inst.targetContext.applicationContext as LanefallApp

    private fun fixture(name: String): File {
        val out = File(inst.targetContext.cacheDir, "fixture-$name")
        inst.context.assets.open("formats/$name").use { i -> out.outputStream().use { i.copyTo(it) } }
        return out
    }

    private fun check(name: String) {
        val file = fixture(name)

        // Streaming playback path, starting part-way in (used after a revive).
        DecoderStream(file.path, 12.0).use { s ->
            val buf = ShortArray(8192)
            var frames = 0L
            while (true) {
                val n = s.read(buf)
                if (n <= 0) break
                frames += n / 2
            }
            val sec = frames.toDouble() / s.sampleRate
            println("LANEFALL $name stream from 12 s: ${"%.2f".format(sec)} s at ${s.sampleRate} Hz")
            assertEquals("$name: audio left after seeking to 12 s", 8.0, sec, 0.15)
        }

        // Full import: copy, decode, analyse, build four levels, save.
        val song = runBlocking { app.repo.importAudio(Uri.fromFile(file)) }
        assertNotNull("$name: import failed (${app.repo.imports.value.lastOrNull()?.error})", song)
        song!!
        val charts = app.repo.loadCharts(song.id)
        assertNotNull("$name: no saved levels", charts)
        val counts = Difficulty.entries.associateWith { d -> charts!!.charts[d]?.notes?.size ?: 0 }
        println("LANEFALL $name: ${"%.2f".format(song.duration)} s, ${"%.1f".format(song.bpm)} BPM, notes $counts")
        assertEquals("$name: duration", 20.0, song.duration, 0.1)
        assertEquals("$name: tempo", 120.0, song.bpm, 2.0)
        for (d in Difficulty.entries) assertTrue("$name: $d level is empty", counts.getValue(d) >= 8)
        assertTrue("$name: Expert should be denser than Easy", counts.getValue(Difficulty.EXPERT) > counts.getValue(Difficulty.EASY))
        runBlocking { app.repo.deleteSong(song.id) }
    }

    @Test fun wav() = check("beat.wav")
    @Test fun mp3() = check("beat.mp3")
    @Test fun ogg() = check("beat.ogg")
    @Test fun m4a() = check("beat.m4a")
    @Test fun flac() = check("beat.flac")
}
