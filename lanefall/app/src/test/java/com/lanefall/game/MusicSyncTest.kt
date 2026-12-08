package com.lanefall.game

import com.lanefall.game.core.Difficulty
import com.lanefall.game.core.NoteType
import com.lanefall.game.gen.AudioAnalyzer
import com.lanefall.game.gen.BeatGrid
import com.lanefall.game.gen.BuiltinSongs
import com.lanefall.game.gen.ChartBuilder
import com.lanefall.game.gen.MonoResampler
import org.junit.Assert.assertTrue
import org.junit.Test
import kotlin.math.abs

/**
 * Runs the full import pipeline on the three built-in songs (synthesized audio
 * with hi-hats, arpeggios and off-beat chords under the tune) and checks the
 * tiles against the written score: Hard and Expert must sit on the melody or a
 * beat at least as often as Normal does, and never far below 60% (most rows on
 * the tune), while having no more tiles than Normal.
 */
class MusicSyncTest {
    @Test
    fun harderLevelsFollowTheMusicMoreClosely() {
        for (song in BuiltinSongs.songs) {
            val mono = MonoResampler.fromShorts(BuiltinSongs.render(song), 2, BuiltinSongs.SAMPLE_RATE)
            val a = AudioAnalyzer.analyze(mono)
            val grid = BeatGrid(a.beats, 60 / a.bpm, a.downbeatPhase)
            val set = ChartBuilder.buildAll(a.events, grid, a.bpm, a.duration, a::energyAt, 42)
            val bl = song.beatLen
            val mel = song.notes.map { it.beat * bl }
            val beats = (0..song.totalBeats.toInt()).map { it * bl }
            println("== ${song.title} (${mel.size} melody notes, ${"%.0f".format(song.duration)} s)")
            val share = HashMap<Difficulty, Double>()
            for (d in Difficulty.entries) {
                val c = set.charts[d]!!
                val rows = c.notes.map { it.t }.distinct()
                val onMel = rows.count { r -> mel.any { abs(it - r) < 0.04 } }
                val onBeat = rows.count { r -> mel.any { abs(it - r) < 0.04 } || beats.any { abs(it - r) < 0.04 } }
                val melCovered = mel.count { m -> rows.any { abs(it - m) < 0.04 } }
                println("%-6s travel %.2f  tiles %3d rows %3d  rows on melody %3.0f%%  on melody/beat %3.0f%%  melody notes played %3.0f%%  holds %d doubles %d slides %d".format(
                    d.label, c.travel, c.notes.size, rows.size, 100.0 * onMel / rows.size, 100.0 * onBeat / rows.size,
                    100.0 * melCovered / mel.size, c.notes.count { it.type == NoteType.HOLD },
                    c.notes.groupBy { it.t }.values.count { it.size > 1 }, c.notes.count { it.type == NoteType.SLIDE }))
                share[d] = onBeat.toDouble() / rows.size
            }
            for (d in listOf(Difficulty.HARD, Difficulty.EXPERT)) {
                assertTrue("${song.title} $d on music ${share[d]} vs Normal ${share[Difficulty.NORMAL]}", share[d]!! >= share[Difficulty.NORMAL]!!)
                assertTrue("${song.title} $d on music ${share[d]}", share[d]!! >= 0.6)
                assertTrue(set.charts[d]!!.notes.size <= set.charts[Difficulty.NORMAL]!!.notes.size + 2)
            }
        }
    }
}
