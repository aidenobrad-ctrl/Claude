package com.lanefall.game

import com.lanefall.game.core.Chart
import com.lanefall.game.core.Difficulty
import com.lanefall.game.core.EngineConfig
import com.lanefall.game.core.EngineListener
import com.lanefall.game.core.EngineState
import com.lanefall.game.core.GameEngine
import com.lanefall.game.core.GameNote
import com.lanefall.game.core.Judgement
import com.lanefall.game.core.NoteSpec
import com.lanefall.game.core.NoteType
import com.lanefall.game.core.Timing
import com.lanefall.game.gen.BuiltinSongs
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertTrue
import org.junit.Test

class GameEngineTest {
    private class Recorder : EngineListener {
        val plays = ArrayList<Double>()
        var fails = 0
        var stops = 0
        var rounds = 0
        override fun playFrom(songTime: Double) { plays.add(songTime) }
        override fun stopAudio() { stops++ }
        override fun onFail() { fails++ }
        override fun onRoundClear(round: Int) { rounds++ }
    }

    private fun chart(vararg notes: NoteSpec) = Chart(Difficulty.NORMAL, 120.0, 1.5, 30.0, notes.toList())

    private fun started(c: Chart, cfg: EngineConfig = EngineConfig()): Pair<GameEngine, Recorder> {
        val e = GameEngine(c, cfg)
        val r = Recorder()
        e.listener = r
        e.pointerDown(0, e.startLane, e.startTime, e.startTime)
        assertEquals(EngineState.PLAYING, e.state)
        assertEquals(e.startTime, r.plays.single(), 1e-9)
        return e to r
    }

    /** Steps the clock from [from] to [to] in 1/120 s frames. */
    private fun run(e: GameEngine, from: Double, to: Double) {
        var t = from
        while (t < to) { e.update(t); t += 1.0 / 120 }
        e.update(to)
    }

    @Test
    fun startTileStartsTheSong() {
        val e = GameEngine(chart(NoteSpec(3.0, 2)))
        val r = Recorder(); e.listener = r
        e.pointerDown(0, (e.startLane + 1) % 4, e.startTime, e.startTime)
        assertEquals(EngineState.READY, e.state)
        e.pointerDown(0, e.startLane, e.startTime, e.startTime)
        assertEquals(EngineState.PLAYING, e.state)
        assertTrue(e.startTime <= 2.0)
    }

    @Test
    fun judgementsFollowTimingWindows() {
        val (e, _) = started(chart(NoteSpec(3.0, 0), NoteSpec(4.0, 1), NoteSpec(5.0, 2)))
        run(e, e.startTime, 3.0)
        e.pointerDown(1, 0, 3.03, 3.03)
        run(e, 3.0, 4.0)
        e.pointerDown(2, 1, 3.92, 3.92)
        run(e, 4.0, 5.0)
        e.pointerDown(3, 2, 5.13, 5.13)
        assertEquals(listOf(Judgement.PERFECT, Judgement.GREAT, Judgement.GOOD), e.notes.map { it.judgement })
        assertEquals(3 + 2 + 1, e.score)
        assertEquals(3, e.combo)
    }

    @Test
    fun missedTileFailsAndReviveRewinds() {
        val (e, r) = started(chart(NoteSpec(3.0, 0), NoteSpec(5.0, 1), NoteSpec(5.5, 3)))
        run(e, e.startTime, 3.0)
        e.pointerDown(1, 0, 3.0, 3.0)
        run(e, 3.0, 5.0 + Timing.LATE + 0.02)
        assertEquals(EngineState.FAILED, e.state)
        assertEquals(1, r.fails)
        assertEquals(1, e.failNote!!.lane)
        // Revive: resume 2 s before the missed tile after a 3 s countdown.
        e.revive()
        assertEquals(EngineState.COUNTDOWN, e.state)
        assertEquals(3.0, e.resumeAt, 1e-9)
        assertEquals(0.0, r.plays.last(), 1e-9)
        assertEquals(1, e.revivesUsed)
        assertEquals(GameNote.HIT, e.notes[0].state)
        assertEquals(GameNote.PENDING, e.notes[1].state)
        // During the countdown the board is frozen at the resume point.
        assertEquals(3.0, e.displayTime(1.0), 1e-9)
        assertEquals(2.0, e.countdownLeft(1.0), 1e-9)
        run(e, 0.0, 5.0)
        assertEquals(EngineState.PLAYING, e.state)
        e.pointerDown(2, 1, 5.0, 5.0)
        run(e, 5.0, 5.5)
        e.pointerDown(3, 3, 5.5, 5.5)
        run(e, 5.5, 7.0)
        assertEquals(EngineState.ROUND_CLEAR, e.state)
        assertEquals(3, e.stars)
    }

    @Test
    fun tappingEmptyLaneFailsOnlyInStrictMode() {
        val c = chart(NoteSpec(3.0, 0), NoteSpec(6.0, 1))
        val (strict, _) = started(c)
        run(strict, strict.startTime, 3.0)
        strict.pointerDown(1, 0, 3.0, 3.0)
        run(strict, 3.0, 4.0)
        strict.pointerDown(2, 3, 4.0, 4.0)
        assertEquals(EngineState.FAILED, strict.state)
        assertEquals(3, strict.failLane)

        val (relaxed, _) = started(c, EngineConfig(strict = false))
        run(relaxed, relaxed.startTime, 3.0)
        relaxed.pointerDown(1, 0, 3.0, 3.0)
        run(relaxed, 3.0, 4.0)
        relaxed.pointerDown(2, 3, 4.0, 4.0)
        assertEquals(EngineState.PLAYING, relaxed.state)
    }

    @Test
    fun wrongTapRightAfterAHitIsForgiven() {
        val (e, _) = started(chart(NoteSpec(3.0, 1), NoteSpec(6.0, 1)))
        run(e, e.startTime, 3.0)
        e.pointerDown(1, 1, 3.0, 3.0)
        e.pointerDown(2, 2, 3.05, 3.05)
        assertEquals(EngineState.PLAYING, e.state)
    }

    @Test
    fun tappingATileFarUpTheScreenStillHitsIt() {
        val (e, _) = started(chart(NoteSpec(3.0, 2)))
        e.tileTime = 0.3
        run(e, e.startTime, 2.2)
        // 0.8 s early, but the finger is on the tile.
        e.pointerDown(1, 2, 2.2, 3.1)
        assertEquals(GameNote.HIT, e.notes[0].state)
        assertEquals(Judgement.GOOD, e.notes[0].judgement)
    }

    @Test
    fun holdScoresWhileHeldAndEarlyReleaseDoesNotFail() {
        val c = chart(NoteSpec(3.0, 0, NoteType.HOLD, 5.0), NoteSpec(8.0, 0, NoteType.HOLD, 10.0), NoteSpec(12.0, 3))
        val (e, _) = started(c)
        run(e, e.startTime, 3.0)
        e.pointerDown(1, 0, 3.0, 3.0)
        run(e, 3.0, 5.1)
        e.pointerUp(1, 5.1)
        val full = e.score
        // 2 s held at 0.5 s per tick = 4 ticks, +3 perfect, +2 bonus.
        assertEquals(3 + 4 + Timing.HOLD_COMPLETE_BONUS, full)
        assertTrue(e.notes[0].holdComplete)

        run(e, 5.1, 8.0)
        e.pointerDown(2, 0, 8.0, 8.0)
        run(e, 8.0, 9.0)
        e.pointerUp(2, 9.0)
        run(e, 9.0, 11.0)
        assertEquals(EngineState.PLAYING, e.state)
        assertFalse(e.notes[1].holdComplete)
        assertEquals(full + 3 + 2, e.score)
    }

    @Test
    fun doubleNeedsBothTiles() {
        val c = chart(NoteSpec(3.0, 0), NoteSpec(3.0, 2), NoteSpec(5.0, 1))
        val (e, _) = started(c)
        assertTrue(e.notes[0].isDouble && e.notes[1].isDouble)
        assertFalse(e.notes[2].isDouble)
        run(e, e.startTime, 3.0)
        e.pointerDown(1, 0, 3.0, 3.0)
        run(e, 3.0, 3.3)
        assertEquals(EngineState.FAILED, e.state)
        assertEquals(2, e.failNote!!.lane)
    }

    @Test
    fun slideByDraggingAcrossLanes() {
        val c = chart(
            NoteSpec(3.0, 0, NoteType.SLIDE, 3.0, 7, 0),
            NoteSpec(3.25, 1, NoteType.SLIDE, 3.25, 7, 1),
            NoteSpec(3.5, 2, NoteType.SLIDE, 3.5, 7, 2),
            NoteSpec(6.0, 3),
        )
        val (e, _) = started(c)
        run(e, e.startTime, 3.0)
        e.pointerDown(1, 0, 3.0, 3.0)
        run(e, 3.0, 3.25)
        e.pointerMove(1, 1, 3.25)
        run(e, 3.25, 3.5)
        e.pointerMove(1, 2, 3.5)
        e.pointerUp(1, 3.55)
        assertTrue(e.notes.take(3).all { it.state == GameNote.HIT })
        assertEquals(3, e.combo)
    }

    @Test
    fun slideSkippingLanesStillCountsAndMissedTailDoesNotFail() {
        val c = chart(
            NoteSpec(3.0, 3, NoteType.SLIDE, 3.0, 1, 0),
            NoteSpec(3.2, 2, NoteType.SLIDE, 3.2, 1, 1),
            NoteSpec(3.4, 1, NoteType.SLIDE, 3.4, 1, 2),
            NoteSpec(5.0, 0, NoteType.SLIDE, 5.0, 2, 0),
            NoteSpec(5.2, 1, NoteType.SLIDE, 5.2, 2, 1),
            NoteSpec(5.4, 2, NoteType.SLIDE, 5.4, 2, 2),
            NoteSpec(8.0, 3),
        )
        val (e, _) = started(c)
        run(e, e.startTime, 3.0)
        e.pointerDown(1, 3, 3.0, 3.0)
        run(e, 3.0, 3.35)
        e.pointerMove(1, 1, 3.35) // jumped straight from lane 3 to lane 1
        assertTrue(e.notes.take(3).all { it.state == GameNote.HIT })
        e.pointerUp(1, 3.4)
        run(e, 3.4, 5.0)
        e.pointerDown(2, 0, 5.0, 5.0)
        e.pointerUp(2, 5.05)
        run(e, 5.05, 6.0)
        assertEquals(EngineState.PLAYING, e.state)
        assertEquals(GameNote.MISSED, e.notes[4].state)
        assertEquals(GameNote.MISSED, e.notes[5].state)
        assertEquals(0, e.combo)
    }

    @Test
    fun endlessRoundsAddCrownsAndSpeedUp() {
        val (e, r) = started(chart(NoteSpec(3.0, 1)))
        run(e, e.startTime, 3.0)
        e.pointerDown(1, 1, 3.0, 3.0)
        run(e, 3.0, 4.0)
        assertEquals(EngineState.ROUND_CLEAR, e.state)
        assertEquals(0, e.crowns)
        val travel1 = e.travelTime
        e.nextRound()
        assertEquals(2, e.round)
        assertTrue(e.travelTime < travel1)
        assertEquals(e.startTime - Timing.ROUND_GAP, r.plays.last(), 1e-9)
        run(e, e.startTime - Timing.ROUND_GAP, 3.0)
        e.pointerDown(1, 1, 3.0, 3.0)
        run(e, 3.0, 4.0)
        assertEquals(1, e.crowns)
        assertEquals(2, r.rounds)
    }

    @Test
    fun pauseAndResumeUseACountdown() {
        val (e, r) = started(chart(NoteSpec(3.0, 1), NoteSpec(4.0, 2)))
        run(e, e.startTime, 2.5)
        e.pause(2.5)
        assertEquals(EngineState.PAUSED, e.state)
        e.resume()
        assertEquals(EngineState.COUNTDOWN, e.state)
        assertEquals(2.5 - Timing.PAUSE_COUNTDOWN, r.plays.last(), 1e-9)
        e.pointerDown(1, 1, 0.0, 0.0) // taps during the countdown are ignored
        assertEquals(GameNote.PENDING, e.notes[0].state)
    }

    /** Plays every built-in chart perfectly through the engine. */
    @Test
    fun builtinChartsArePlayableEndToEnd() {
        for (song in BuiltinSongs.songs) {
            val set = BuiltinSongs.charts(song)
            for ((diff, c) in set.charts) {
                val e = GameEngine(c)
                e.listener = Recorder()
                e.pointerDown(0, e.startLane, e.startTime, e.startTime)
                val byTime = e.notes.sortedBy { it.t }
                val releases = ArrayList<Pair<Double, Int>>()
                var t = e.startTime
                var idx = 0
                var pointer = 10
                val slidePointers = HashMap<Int, Int>()
                while (e.state == EngineState.PLAYING && t < c.duration + 5) {
                    while (idx < byTime.size && byTime[idx].t <= t) {
                        val n = byTime[idx]
                        if (n.type == NoteType.SLIDE && n.slidePrev != null) {
                            e.pointerMove(slidePointers[n.spec.group]!!, n.lane, n.t)
                        } else {
                            val p = pointer++
                            e.pointerDown(p, n.lane, n.t, n.t)
                            when (n.type) {
                                NoteType.HOLD -> releases.add(n.end to p)
                                NoteType.SLIDE -> slidePointers[n.spec.group] = p
                                else -> releases.add(n.t + 0.05 to p)
                            }
                        }
                        idx++
                    }
                    val it = releases.iterator()
                    while (it.hasNext()) { val (rt, p) = it.next(); if (rt <= t) { e.pointerUp(p, rt); it.remove() } }
                    e.update(t)
                    t += 1.0 / 120
                }
                assertEquals("${song.title} $diff ended in ${e.state}", EngineState.ROUND_CLEAR, e.state)
                assertEquals(3, e.stars)
                assertNotNull(e.stats())
                assertTrue(e.stats().accuracy > 0.99)
            }
        }
    }
}
