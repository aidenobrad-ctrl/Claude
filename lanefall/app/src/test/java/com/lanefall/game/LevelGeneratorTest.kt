package com.lanefall.game

import com.lanefall.game.core.Chart
import com.lanefall.game.core.Difficulty
import com.lanefall.game.core.LANES
import com.lanefall.game.core.NoteType
import com.lanefall.game.core.tileSeconds
import com.lanefall.game.gen.AudioAnalyzer
import com.lanefall.game.gen.BeatGrid
import com.lanefall.game.gen.BuiltinSongs
import com.lanefall.game.gen.ChartBuilder
import com.lanefall.game.gen.MonoResampler
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.exp
import kotlin.math.sin

class LevelGeneratorTest {

    private fun checkValid(c: Chart, label: String) {
        val notes = c.notes
        assertTrue("$label has notes", notes.isNotEmpty())
        for (i in 1 until notes.size) assertTrue("$label sorted", notes[i].t >= notes[i - 1].t)
        for (n in notes) {
            assertTrue("$label lane", n.lane in 0 until LANES)
            assertTrue("$label end", n.end >= n.t)
        }
        // Tiles in one lane never overlap on screen at the chart's own speed.
        val tileT = tileSeconds(c.travel)
        for (lane in 0 until LANES) {
            val ln = notes.filter { it.lane == lane }
            for (i in 1 until ln.size) {
                val top = maxOf(ln[i - 1].end, ln[i - 1].t + tileT)
                assertTrue("$label overlap in lane $lane at ${ln[i].t}", ln[i].t >= top)
            }
        }
        // Slides come in chains of 3+ adjacent-lane segments moving one way.
        for ((_, chain) in notes.filter { it.type == NoteType.SLIDE }.groupBy { it.group }) {
            assertTrue("$label slide length", chain.size >= 3)
            val s = chain.sortedBy { it.seg }
            val dir = s[1].lane - s[0].lane
            assertTrue(abs(dir) == 1)
            for (k in 1 until s.size) assertEquals(dir, s[k].lane - s[k - 1].lane)
        }
    }

    @Test
    fun melodyBarsAddUp() {
        for (song in BuiltinSongs.songs) {
            for ((i, bar) in song.melody.split("|").withIndex()) {
                val beats = bar.trim().split(Regex("\\s+")).filter { it.isNotBlank() }.sumOf { it.split(":")[1].toDouble() }
                assertEquals("${song.title} bar ${i + 1}", 4.0, beats, 1e-9)
            }
            assertEquals(song.title, song.chordList.size, song.melody.split("|").size)
        }
    }

    @Test
    fun builtinChartsHaveEveryTileTypeAndGetFasterNotBusier() {
        for (song in BuiltinSongs.songs) {
            val set = BuiltinSongs.charts(song)
            val counts = Difficulty.entries.map { set.charts[it]!!.notes.size }
            for ((d, c) in set.charts) checkValid(c, "${song.title} $d")
            checkHarderIsFasterNotBusier(set.charts, song.title)
            val easy = set.charts[Difficulty.EASY]!!.notes
            assertTrue("${song.title} easy has holds", easy.any { it.type == NoteType.HOLD })
            assertTrue("${song.title} easy has no slides", easy.none { it.type == NoteType.SLIDE })
            for (d in listOf(Difficulty.HARD, Difficulty.EXPERT)) {
                val n = set.charts[d]!!.notes
                assertTrue("${song.title} $d holds", n.any { it.type == NoteType.HOLD })
                assertTrue("${song.title} $d doubles", n.groupBy { it.t }.values.any { it.size >= 2 })
            }
            val anySlide = Difficulty.entries.any { d -> set.charts[d]!!.notes.any { it.type == NoteType.SLIDE } }
            assertTrue("${song.title} has slides somewhere", anySlide)
            println("${song.title}: notes per difficulty $counts, " +
                "slides ${Difficulty.entries.map { d -> set.charts[d]!!.notes.count { it.type == NoteType.SLIDE } }}, " +
                "holds ${Difficulty.entries.map { d -> set.charts[d]!!.notes.count { it.type == NoteType.HOLD } }}")
        }
    }

    /**
     * Harder levels fall faster but don't add tiles: Hard and Expert have no
     * more tiles than Normal (a fill beat or two of slack).
     */
    private fun checkHarderIsFasterNotBusier(charts: Map<Difficulty, Chart>, label: String) {
        val travel = Difficulty.entries.map { charts[it]!!.travel }
        for (i in 1 until travel.size) assertTrue("$label speed $travel", travel[i] < travel[i - 1] * 0.95)
        val normal = charts[Difficulty.NORMAL]!!.notes.size
        assertTrue("$label easy", charts[Difficulty.EASY]!!.notes.size <= normal)
        for (d in listOf(Difficulty.HARD, Difficulty.EXPERT)) {
            val n = charts[d]!!.notes.size
            assertTrue("$label $d has $n tiles, Normal $normal", n <= normal + 2)
            assertTrue("$label $d has $n tiles, Normal $normal", n >= normal * 0.8)
        }
    }

    /** Clicks at a known tempo: tempo, beats and onset times should come back. */
    @Test
    fun clickTrackTempoAndOnsets() {
        for (bpm in listOf(90.0, 120.0, 145.0)) {
            val sr = AudioAnalyzer.SAMPLE_RATE
            val secs = 30.0
            val pcm = ShortArray((secs * sr).toInt())
            val beat = 60.0 / bpm
            val clicks = ArrayList<Double>()
            var t = 0.5
            while (t < secs - 0.5) {
                clicks.add(t)
                val s0 = (t * sr).toInt()
                for (i in 0 until (0.05 * sr).toInt()) {
                    val x = i.toDouble() / sr
                    val v = sin(2 * PI * 1000 * x) * exp(-x * 80) * 0.6 + sin(2 * PI * 80 * x) * exp(-x * 30) * 0.3
                    pcm[s0 + i] = (v * 32767).toInt().toShort()
                }
                t += beat
            }
            val a = AudioAnalyzer.analyze(pcm)
            assertEquals("tempo for $bpm", bpm, a.bpm, bpm * 0.02)
            val errs = clicks.map { c -> a.events.minOf { abs(it.t - c) } }
            val found = errs.count { it < 0.03 }
            assertTrue("onsets found for $bpm: $found/${clicks.size}", found >= clicks.size * 0.95)
            val signed = clicks.map { c -> a.events.minBy { abs(it.t - c) }.t - c }.filter { abs(it) < 0.03 }
            println("bpm $bpm detected ${"%.2f".format(a.bpm)} signed onset error ${"%.4f".format(signed.average())}")
            val bias = errs.filter { it < 0.03 }.average()
            assertTrue("onset error $bias", bias < 0.015)
            val beatErr = clicks.drop(2).dropLast(2).map { c -> a.beats.minOf { abs(it - c) } }.sorted()
            assertTrue("beat alignment median ${beatErr[beatErr.size / 2]}", beatErr[beatErr.size / 2] < 0.025)
        }
    }

    /** Runs the full pipeline on a synthesized built-in song, as an imported file would be. */
    @Test
    fun analysedSongMatchesItsScore() {
        val song = BuiltinSongs.songs[1] // Night Circuit, 128 BPM
        val stereo = BuiltinSongs.render(song)
        val mono = MonoResampler.fromShorts(stereo, 2, BuiltinSongs.SAMPLE_RATE)
        assertEquals(song.duration * AudioAnalyzer.SAMPLE_RATE, mono.size.toDouble(), 50.0)
        val start = System.nanoTime()
        val a = AudioAnalyzer.analyze(mono)
        val ms = (System.nanoTime() - start) / 1e6
        println("Analysis of ${"%.1f".format(a.duration)} s took ${"%.0f".format(ms)} ms; bpm=${"%.2f".format(a.bpm)} beats=${a.beats.size} onsets=${a.events.size}")
        assertEquals(128.0, a.bpm, 128 * 0.02)
        // Most melody notes should be detected as onsets.
        val melodyTimes = song.notes.map { it.beat * song.beatLen }
        val hit = melodyTimes.count { m -> a.events.any { abs(it.t - m) < 0.05 } }
        println("melody onsets detected: $hit/${melodyTimes.size}")
        assertTrue(hit >= melodyTimes.size * 0.8)
        // Beats line up with the written beats.
        val beatErr = a.beats.filter { it > 4 && it < song.duration - 4 }.map { b ->
            val k = Math.round(b / song.beatLen)
            abs(b - k * song.beatLen)
        }.sorted()
        assertTrue("beat error ${beatErr[beatErr.size / 2]}", beatErr[beatErr.size / 2] < 0.03)

        val grid = BeatGrid(a.beats, 60 / a.bpm, a.downbeatPhase)
        val set = ChartBuilder.buildAll(a.events, grid, a.bpm, a.duration, a::energyAt, 42)
        checkHarderIsFasterNotBusier(set.charts, "analysed")
        for ((d, c) in set.charts) {
            checkValid(c, "analysed $d")
            // Tiles sit on the music: most land within 60 ms of a detected onset or a beat.
            val near = c.notes.count { n -> a.events.any { abs(it.t - n.t) < 0.06 } || a.beats.any { abs(it - n.t) < 0.03 } }
            assertTrue("$d sync $near/${c.notes.size}", near >= c.notes.size * 0.9)
            println("analysed $d: ${c.notes.size} notes, ${c.notes.count { it.type == NoteType.HOLD }} holds, " +
                "${c.notes.count { it.type == NoteType.SLIDE }} slide segs, ${c.notes.groupBy { it.t }.values.count { it.size > 1 }} doubles")
        }
    }

    @Test
    fun resamplerKeepsPitchAndLength() {
        val rate = 48000
        val secs = 2.0
        val pcm = ShortArray((rate * secs).toInt() * 2) { i ->
            val f = i / 2
            (sin(2 * PI * 440 * f / rate) * 20000).toInt().toShort()
        }
        val mono = MonoResampler.fromShorts(pcm, 2, rate)
        assertEquals(secs * AudioAnalyzer.SAMPLE_RATE, mono.size.toDouble(), 3.0)
        // Count zero crossings: 440 Hz -> 880 per second.
        var zc = 0
        for (i in 1 until mono.size) if ((mono[i - 1] < 0) != (mono[i] < 0)) zc++
        assertEquals(880.0 * secs, zc.toDouble(), 10.0)
    }
}
