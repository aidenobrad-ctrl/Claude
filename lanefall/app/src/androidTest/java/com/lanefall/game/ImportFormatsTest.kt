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
import kotlin.math.sqrt

/**
 * Runs on a phone or emulator. The same 8-second beat (120 BPM kick plus a
 * melody) is saved as WAV (22 kHz mono), MP3, OGG Vorbis, M4A AAC and FLAC
 * (48 kHz, 24-bit). Each must decode fully and from a seek point with
 * Android's decoders; one goes through the whole import (copy, analyse,
 * build and save four levels).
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

    private fun decodes(name: String) {
        val file = fixture(name)

        // Streaming playback path, starting part-way in (used after a revive).
        DecoderStream(file.path, 4.0).use { s ->
            val buf = ShortArray(8192)
            var frames = 0L
            while (true) {
                val n = s.read(buf)
                if (n <= 0) break
                frames += n / 2
            }
            val sec = frames.toDouble() / s.sampleRate
            println("LANEFALL $name stream from 4 s: ${"%.3f".format(sec)} s at ${s.sampleRate} Hz")
            assertEquals("$name: audio left after seeking to 4 s", 4.0, sec, 0.1)
        }

        // Whole-file decode to the analyser's 22 kHz mono.
        val (mono, seconds) = DecoderStream.decodeForAnalysis(file.path) {}
        var sum = 0.0
        for (v in mono) sum += v.toDouble() * v
        val rms = sqrt(sum / mono.size) / 32768.0
        println("LANEFALL $name full decode: ${"%.3f".format(seconds)} s, ${mono.size} samples, rms ${"%.3f".format(rms)}")
        assertEquals("$name: duration", 8.0, seconds, 0.06)
        assertEquals("$name: analysis samples", 8.0 * 22050, mono.size.toDouble(), 22050 * 0.06)
        assertTrue("$name: decoded audio is silent", rms > 0.05)
    }

    @Test fun wavDecodes() = decodes("beat.wav")
    @Test fun mp3Decodes() = decodes("beat.mp3")
    @Test fun oggDecodes() = decodes("beat.ogg")
    @Test fun m4aDecodes() = decodes("beat.m4a")
    @Test fun flacDecodes() = decodes("beat.flac")

    @Test fun importBuildsLevels() {
        val file = fixture("beat.ogg")
        val song = runBlocking { app.repo.importAudio(Uri.fromFile(file)) }
        assertNotNull("import failed (${app.repo.imports.value.lastOrNull()?.error})", song)
        song!!
        val charts = app.repo.loadCharts(song.id)
        assertNotNull("no saved levels", charts)
        val counts = Difficulty.entries.associateWith { d -> charts!!.charts[d]?.notes?.size ?: 0 }
        println("LANEFALL import beat.ogg: ${"%.2f".format(song.duration)} s, ${"%.2f".format(song.bpm)} BPM, notes $counts")
        assertEquals("duration", 8.0, song.duration, 0.06)
        assertEquals("tempo", 120.0, song.bpm, 2.0)
        for (d in Difficulty.entries) assertTrue("$d level is empty", counts.getValue(d) >= 8)
        assertTrue("Expert should be denser than Easy", counts.getValue(Difficulty.EXPERT) > counts.getValue(Difficulty.EASY))
        assertTrue("library entry missing", app.repo.library.value.songs.any { it.id == song.id })
        runBlocking { app.repo.deleteSong(song.id) }
    }
}
