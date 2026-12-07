package com.lanefall.game

import com.lanefall.game.gen.AudioAnalyzer
import com.lanefall.game.gen.BeatGrid
import com.lanefall.game.gen.ChartBuilder
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File
import java.nio.ByteBuffer
import java.nio.ByteOrder

/** The on-device import test's fixture, analysed on the JVM (it is 22050 Hz mono WAV). */
class FixtureCheck {
    @Test fun beatFixture() {
        val f = File("src/androidTest/assets/formats/beat.wav")
        val bytes = f.readBytes()
        val bb = ByteBuffer.wrap(bytes, 44, bytes.size - 44).order(ByteOrder.LITTLE_ENDIAN)
        val pcm = ShortArray((bytes.size - 44) / 2) { bb.short }
        val a = AudioAnalyzer.analyze(pcm)
        val set = ChartBuilder.buildAll(a.events, BeatGrid(a.beats, 60.0 / a.bpm, a.downbeatPhase), a.bpm, pcm.size / 22050.0, a::energyAt, 1L)
        println("FIXTURE bpm=${a.bpm} counts=${set.charts.mapValues { it.value.notes.size }}")
        assertEquals(120.0, a.bpm, 2.0)
        assertEquals(8.0, pcm.size / 22050.0, 0.01)
        assertTrue(set.charts.values.all { it.notes.size >= 8 })
    }
}
