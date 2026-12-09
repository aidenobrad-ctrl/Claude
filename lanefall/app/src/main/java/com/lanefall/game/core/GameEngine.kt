package com.lanefall.game.core

import kotlin.math.abs
import kotlin.math.floor
import kotlin.math.max
import kotlin.math.min
import kotlin.math.pow

enum class Judgement(val label: String, val points: Int, val weight: Double) {
    PERFECT("PERFECT", 3, 1.0),
    GREAT("GREAT", 2, 0.7),
    GOOD("GOOD", 1, 0.4),
}

/** Timing windows in seconds. */
object Timing {
    const val PERFECT = 0.050
    const val GREAT = 0.100
    /** A tile still unhit this long after its time is missed (at least; see [LATE_TILE_SHARE]). */
    const val LATE = 0.150
    /**
     * A tile is only missed once this share of its height has passed the hit
     * line, so a tile you can still see is a tile you can still tap.
     */
    const val LATE_TILE_SHARE = 0.75
    /** A tap this early still hits the next tile in the lane, even outside the tile. */
    const val EARLY = 0.300
    /** A tap this far past the side of a tile, as a share of a lane's width, still hits it. */
    const val SIDE_SLOP = 0.4
    /** A tap this far above or below a tile, as a share of the tile's height, still hits it. */
    const val END_SLOP = 0.5
    /** Releasing a long tile this close to its end counts as holding it to the end. */
    const val HOLD_RELEASE_GRACE = 0.12
    /** An empty-lane tap this soon after a hit in the same or next lane is forgiven. */
    const val WRONG_TAP_GRACE = 0.15
    /** After a revive, play resumes this many seconds before the mistake. */
    const val REVIVE_REWIND = 2.0
    const val REVIVE_COUNTDOWN = 3.0
    const val PAUSE_COUNTDOWN = 3.0
    const val ROUND_GAP = 1.5
    /** Each endless round scrolls this much faster than the one before. */
    const val ROUND_SPEEDUP = 1.12
    const val HOLD_COMPLETE_BONUS = 2
    /** Extra points for each slide tile reached by dragging. */
    const val DRAG_BONUS = 2
    /** Extra points for a whole slide done in one drag. */
    const val SLIDE_COMPLETE_BONUS = 5
    /** Points for a slide tile tapped on its own instead of dragged to (judged as Good). */
    const val TAPPED_SEGMENT_POINTS = 1
    /** A combo celebration every this many hits. */
    const val COMBO_MILESTONE = 25
}

class GameNote(val spec: NoteSpec, val index: Int) {
    val t: Double = spec.t
    val lane: Int = spec.lane
    val type: NoteType = spec.type
    val end: Double = if (spec.type == NoteType.HOLD) max(spec.end, spec.t) else spec.t

    var state = PENDING
    var judgement: Judgement? = null
    var hitAt = 0.0
    var isDouble = false
    var slidePrev: GameNote? = null
    var slideNext: GameNote? = null

    var holdPointer = -1
    var holding = false
    var holdEndedAt = Double.NaN
    var holdTicks = 0
    var holdComplete = false
    /** A slide tile reached by dragging (not tapped on its own). */
    var dragged = false

    val isSlideHead: Boolean get() = type == NoteType.SLIDE && slidePrev == null

    fun reset() {
        state = PENDING; judgement = null; hitAt = 0.0
        holdPointer = -1; holding = false; holdEndedAt = Double.NaN; holdTicks = 0; holdComplete = false
        dragged = false
    }

    companion object {
        const val PENDING = 0
        const val HIT = 1
        /** Missed without failing (a slide segment after its head). */
        const val MISSED = 2
    }
}

enum class EngineState { READY, COUNTDOWN, PLAYING, PAUSED, FAILED, ROUND_CLEAR, FINISHED }

data class EngineConfig(
    /** Tapping an empty lane ends the run (as in the original genre). */
    val strict: Boolean = true,
    /** Replay the song faster after it is cleared, for crowns. */
    val endless: Boolean = true,
    /** Player's scroll speed multiplier (1.0 = chart default). */
    val userSpeed: Double = 1.0,
)

/**
 * Something the renderer should animate and the phone may buzz for.
 * [value] is the bonus points (HIT, SLIDE_DONE) or the combo (COMBO).
 */
class FxEvent(
    val kind: Int,
    val lane: Int,
    val time: Double,
    val judgement: Judgement?,
    val note: GameNote?,
    val value: Int = 0,
) {
    companion object {
        const val HIT = 0
        const val SLIDE_MISS = 1
        const val FAIL_MISS = 2
        const val FAIL_TAP = 3
        const val HOLD_DONE = 4
        const val STAR = 5
        const val ROUND = 6
        /** A whole slide was dragged; [value] is the bonus. */
        const val SLIDE_DONE = 7
        /** The combo reached a multiple of [Timing.COMBO_MILESTONE]; [value] is the combo. */
        const val COMBO = 8
        /** A long tile being held earned another point. */
        const val HOLD_TICK = 9
    }
}

interface EngineListener {
    /** The audio should play from [songTime] (negative = lead-in silence) now. */
    fun playFrom(songTime: Double) {}
    fun stopAudio() {}
    fun onFail() {}
    fun onRoundClear(round: Int) {}
}

data class GameStats(
    val score: Int,
    val stars: Int,
    val crowns: Int,
    val perfect: Int,
    val great: Int,
    val good: Int,
    val maxCombo: Int,
    val accuracy: Double,
    val roundsCleared: Int,
    val revivesUsed: Int,
    val cleared: Boolean,
)

/**
 * The rules of the game, independent of Android. All times are game seconds
 * (the audio clock minus the player's offset). Call [update] every frame and the
 * pointer methods as touches arrive; read state for drawing.
 */
class GameEngine(val chart: Chart, val config: EngineConfig = EngineConfig()) {
    val notes: List<GameNote> = chart.notes.sortedWith(compareBy({ it.t }, { it.lane })).mapIndexed { i, s -> GameNote(s, i) }
    private val laneNotes: Array<List<GameNote>> = Array(LANES) { l -> notes.filter { it.lane == l } }
    private val laneCursor = IntArray(LANES)
    private var missCursor = 0

    var listener: EngineListener = object : EngineListener {}
    val fx = ArrayList<FxEvent>()

    var state = EngineState.READY
        private set

    val firstTime: Double = notes.firstOrNull()?.t ?: 0.0
    val lastEnd: Double = notes.maxOfOrNull { it.end } ?: 0.0
    val startLane: Int = notes.firstOrNull()?.lane ?: 1
    /** Game time when the start tile sits on the hit line. */
    val startTime: Double = firstTime - max(1.0, chart.baseTravelSafe() * 0.6)

    var round = 1
        private set
    var resumeAt = startTime
        private set
    var pausedAt = 0.0
        private set
    var failNote: GameNote? = null
        private set
    var failLane = -1
        private set
    var failTime = 0.0
        private set
    /** Where the board shows the mistake (time coordinate of the hit line). */
    var failShowTime = 0.0
        private set
    var failTouchTime = 0.0
        private set

    var score = 0
        private set
    var combo = 0
        private set
    var maxCombo = 0
        private set
    var perfect = 0
        private set
    var great = 0
        private set
    var good = 0
        private set
    var stars = 0
        private set
    var roundsCleared = 0
        private set
    var revivesUsed = 0
        private set
    val crowns: Int get() = min(3, max(0, roundsCleared - 1))

    /** Height of a tap tile in seconds of scroll; set by the view from its geometry. */
    var tileTime = 0.25
    /** Extra touch slop around tiles, in seconds of scroll. */
    var touchPadTime = 0.04

    /** Seconds after its time that an unhit tile counts as missed. */
    val lateWindow: Double get() = max(Timing.LATE, Timing.LATE_TILE_SHARE * tileTime)

    private val activeHolds = ArrayList<GameNote>()
    // Fingers following slides: pointer id, last slide tile reached, lane under the finger.
    private val slideId = IntArray(MAX_POINTERS) { -1 }
    private val slideAt = arrayOfNulls<GameNote>(MAX_POINTERS)
    private val slideLane = IntArray(MAX_POINTERS)
    private val lastHitByLane = DoubleArray(LANES) { -1e9 }
    private val holdTick: Double = (60.0 / chart.bpm).coerceIn(0.25, 0.6)

    init {
        // Doubles: two or more notes starting together in different lanes.
        var i = 0
        while (i < notes.size) {
            var j = i + 1
            while (j < notes.size && notes[j].t - notes[i].t < 0.002) j++
            if (j - i >= 2) for (k in i until j) if (notes[k].type != NoteType.SLIDE) notes[k].isDouble = true
            i = j
        }
        // Slide chains.
        notes.filter { it.type == NoteType.SLIDE }.groupBy { it.spec.group }.values.forEach { chain ->
            val sorted = chain.sortedBy { it.spec.seg }
            for (k in sorted.indices) {
                if (k > 0) sorted[k].slidePrev = sorted[k - 1]
                if (k < sorted.size - 1) sorted[k].slideNext = sorted[k + 1]
            }
        }
    }

    private fun Chart.baseTravelSafe() = if (travel > 0) travel else 1.5

    /** Scroll speed multiplier for this round (endless rounds get faster). */
    val roundSpeed: Double get() = Timing.ROUND_SPEEDUP.pow(round - 1)

    /** Seconds a tile takes from the top of the screen to the hit line now. */
    val travelTime: Double get() = chart.baseTravelSafe() / (config.userSpeed * roundSpeed)

    /** Which time sits on the hit line, given the clock time [t]. */
    fun displayTime(t: Double): Double = when (state) {
        EngineState.READY -> startTime
        EngineState.COUNTDOWN -> max(t, resumeAt)
        EngineState.PAUSED -> pausedAt
        EngineState.FAILED -> failTime
        else -> t
    }

    /** Seconds left in a countdown, or 0. */
    fun countdownLeft(t: Double): Double = if (state == EngineState.COUNTDOWN) max(0.0, resumeAt - t) else 0.0

    fun progressAt(t: Double): Double {
        val span = lastEnd - firstTime
        if (span <= 0) return 1.0
        return ((t - firstTime) / span).coerceIn(0.0, 1.0)
    }

    // ---------------------------------------------------------------- input

    /**
     * A finger went down. [lane] is the lane under it, [t] the game time of the
     * event and [touchT] the time coordinate of the spot touched on the board.
     * [laneX] is the finger's position across the board in lanes (0 to [LANES]),
     * used to forgive taps that land just beside a tile.
     */
    fun pointerDown(pointerId: Int, lane: Int, t: Double, touchT: Double, laneX: Double = lane + 0.5) {
        if (lane !in 0 until LANES) return
        when (state) {
            EngineState.READY -> {
                if (lane == startLane) begin()
                return
            }
            EngineState.PLAYING -> Unit
            else -> return
        }
        val target = findTarget(lane, laneX, t, touchT)
        if (target != null) {
            hit(target, t, pointerId, dragged = false)
            if (target.type == NoteType.SLIDE) slotOf(pointerId).let { if (it >= 0) slideLane[it] = lane }
            return
        }
        if (!config.strict) return
        if (activeHolds.any { it.lane == lane }) return
        for (l in max(0, lane - 1)..min(LANES - 1, lane + 1)) {
            if (t - lastHitByLane[l] < Timing.WRONG_TAP_GRACE) return
        }
        fail(null, lane, t, touchT)
    }

    /** A finger moved into [lane]. Fingers following a slide collect its tiles. */
    fun pointerMove(pointerId: Int, lane: Int, t: Double) {
        if (state != EngineState.PLAYING) return
        val slot = slotOf(pointerId)
        if (slot < 0) return
        slideLane[slot] = lane
        advanceSlide(slot, t, release = false)
    }

    /**
     * Collects the slide tiles the finger in [slot] has reached. A tile is
     * collected when it is due, so a finger that gets there early still scores
     * Perfect. On [release], tiles due within [Timing.EARLY] are collected too.
     */
    private fun advanceSlide(slot: Int, t: Double, release: Boolean) {
        var cur = slideAt[slot] ?: return
        val lane = slideLane[slot]
        val id = slideId[slot]
        while (true) {
            val next = cur.slideNext ?: break
            if (next.state != GameNote.PENDING) { cur = next; continue }
            val dir = next.lane - cur.lane
            val reached = if (dir > 0) lane >= next.lane else if (dir < 0) lane <= next.lane else lane == next.lane
            if (!reached) break
            if (next.t - t > (if (release) Timing.EARLY else 0.0)) break
            hit(next, t, id, dragged = true)
            if (state != EngineState.PLAYING) return
            cur = next
        }
        if (slideId[slot] == id) slideAt[slot] = cur
    }

    private fun slotOf(pointerId: Int): Int {
        for (i in 0 until MAX_POINTERS) if (slideId[i] == pointerId) return i
        return -1
    }

    private fun followSlide(pointerId: Int, n: GameNote) {
        var slot = slotOf(pointerId)
        if (slot < 0) {
            slot = slideId.indexOf(-1)
            if (slot < 0) slot = 0
            slideLane[slot] = n.lane
        }
        slideId[slot] = pointerId
        slideAt[slot] = n
    }

    private fun clearSlides() {
        slideId.fill(-1)
        slideAt.fill(null)
    }

    fun pointerUp(pointerId: Int, t: Double) {
        val slot = slotOf(pointerId)
        if (slot >= 0) {
            if (state == EngineState.PLAYING) advanceSlide(slot, t, release = true)
            slideId[slot] = -1
            slideAt[slot] = null
        }
        if (state != EngineState.PLAYING) return
        val it = activeHolds.iterator()
        while (it.hasNext()) {
            val n = it.next()
            if (n.holdPointer != pointerId) continue
            if (t >= n.end - Timing.HOLD_RELEASE_GRACE) {
                completeHold(n, t)
            } else {
                awardHoldTicks(n, t)
                n.holding = false
                n.holdEndedAt = t
            }
            it.remove()
        }
    }

    /**
     * The tile a tap at ([laneX], [touchT]) is meant for: the next tile in the
     * finger's lane if it is close in time or the finger is on or near it;
     * otherwise a tile in the next lane over if the finger landed within
     * [Timing.SIDE_SLOP] of a lane's width beside it.
     */
    private fun findTarget(lane: Int, laneX: Double, t: Double, touchT: Double): GameNote? {
        candidate(lane, t, touchT)?.let { return it }
        val into = (laneX - lane).coerceIn(0.0, 1.0)
        val left = if (lane > 0 && into < Timing.SIDE_SLOP) candidate(lane - 1, t, touchT) else null
        val right = if (lane < LANES - 1 && 1 - into < Timing.SIDE_SLOP) candidate(lane + 1, t, touchT) else null
        return when {
            left == null -> right
            right == null -> left
            into < 0.5 -> left
            else -> right
        }
    }

    private fun candidate(lane: Int, t: Double, touchT: Double): GameNote? {
        val list = laneNotes[lane]
        var i = laneCursor[lane]
        while (i < list.size && list[i].state != GameNote.PENDING) i++
        laneCursor[lane] = i
        if (i >= list.size) return null
        val n = list[i]
        val height = if (n.type == NoteType.HOLD) max(tileTime, n.end - n.t) else tileTime
        val pad = max(touchPadTime, Timing.END_SLOP * tileTime)
        val inTime = n.t - t <= Timing.EARLY && t - n.t <= lateWindow
        val inRect = touchT >= n.t - pad && touchT <= n.t + height + pad
        return if (inTime || inRect) n else null
    }

    private fun judge(dt: Double, lenient: Boolean): Judgement {
        val a = abs(dt) * if (lenient) 0.5 else 1.0
        return when {
            a <= Timing.PERFECT -> Judgement.PERFECT
            a <= Timing.GREAT -> Judgement.GREAT
            else -> Judgement.GOOD
        }
    }

    /**
     * Scores a tile. A slide tile after the first one scores best when the
     * finger dragged to it ([dragged]): its timing is judged leniently and it
     * earns [Timing.DRAG_BONUS]. Tapped on its own, it counts as Good.
     */
    private fun hit(n: GameNote, t: Double, pointerId: Int, dragged: Boolean) {
        val segment = n.type == NoteType.SLIDE && n.slidePrev != null
        val j = when {
            segment && dragged -> judge(t - n.t, lenient = true)
            segment -> Judgement.GOOD
            else -> judge(t - n.t, lenient = false)
        }
        val bonus = if (segment && dragged) Timing.DRAG_BONUS else 0
        n.state = GameNote.HIT
        n.judgement = j
        n.hitAt = t
        n.dragged = segment && dragged
        score += (if (segment && !dragged) Timing.TAPPED_SEGMENT_POINTS else j.points) + bonus
        combo++
        if (combo > maxCombo) maxCombo = combo
        when (j) {
            Judgement.PERFECT -> perfect++
            Judgement.GREAT -> great++
            Judgement.GOOD -> good++
        }
        lastHitByLane[n.lane] = t
        fx.add(FxEvent(FxEvent.HIT, n.lane, t, j, n, bonus))
        if (combo % Timing.COMBO_MILESTONE == 0) fx.add(FxEvent(FxEvent.COMBO, n.lane, t, null, n, combo))
        when (n.type) {
            NoteType.HOLD -> {
                n.holding = true
                n.holdPointer = pointerId
                activeHolds.add(n)
            }
            NoteType.SLIDE -> {
                followSlide(pointerId, n)
                if (segment && dragged && n.slideNext == null) {
                    // The whole slide in one drag?
                    var p: GameNote = n
                    var all = true
                    while (true) {
                        val prev = p.slidePrev ?: break
                        if (!p.dragged) { all = false; break }
                        p = prev
                    }
                    if (all) {
                        score += Timing.SLIDE_COMPLETE_BONUS
                        fx.add(FxEvent(FxEvent.SLIDE_DONE, n.lane, t, null, n, Timing.SLIDE_COMPLETE_BONUS))
                    }
                }
            }
            NoteType.TAP -> Unit
        }
    }

    private fun awardHoldTicks(n: GameNote, t: Double, announce: Boolean = false) {
        val until = min(t, n.end)
        val ticks = max(0, floor((until - n.t) / holdTick + 1e-9).toInt())
        if (ticks > n.holdTicks) {
            score += ticks - n.holdTicks
            n.holdTicks = ticks
            if (announce) fx.add(FxEvent(FxEvent.HOLD_TICK, n.lane, t, null, n, ticks))
        }
    }

    private fun completeHold(n: GameNote, t: Double) {
        awardHoldTicks(n, n.end)
        n.holding = false
        n.holdComplete = true
        n.holdEndedAt = min(t, n.end)
        score += Timing.HOLD_COMPLETE_BONUS
        fx.add(FxEvent(FxEvent.HOLD_DONE, n.lane, t, null, n))
    }

    // ---------------------------------------------------------------- flow

    private fun begin() {
        state = EngineState.PLAYING
        listener.playFrom(startTime)
    }

    fun update(t: Double) {
        when (state) {
            EngineState.COUNTDOWN -> {
                if (t < resumeAt) return
                state = EngineState.PLAYING
            }
            EngineState.PLAYING -> Unit
            else -> return
        }
        // Long tiles being held.
        var k = activeHolds.size - 1
        while (k >= 0) {
            val n = activeHolds[k]
            awardHoldTicks(n, t, announce = true)
            if (t >= n.end) {
                completeHold(n, t)
                activeHolds.removeAt(k)
            }
            k--
        }
        // Fingers following slides pick up tiles as they come due.
        for (i in 0 until MAX_POINTERS) {
            if (slideId[i] >= 0) advanceSlide(i, t, release = false)
            if (state != EngineState.PLAYING) return
        }
        // Tiles that went past the line.
        val late = lateWindow
        while (missCursor < notes.size && notes[missCursor].t + late < t) {
            val n = notes[missCursor]
            if (n.state == GameNote.PENDING) {
                if (n.type == NoteType.SLIDE && n.slidePrev != null) {
                    n.state = GameNote.MISSED
                    combo = 0
                    fx.add(FxEvent(FxEvent.SLIDE_MISS, n.lane, t, null, n))
                } else {
                    fail(n, n.lane, t, n.t)
                    return
                }
            }
            missCursor++
        }
        // Stars at a third, two thirds and the end of the first round.
        if (round == 1) {
            val p = progressAt(t)
            val s = when {
                p >= 2.0 / 3.0 -> 2
                p >= 1.0 / 3.0 -> 1
                else -> 0
            }
            if (s > stars) {
                stars = s
                fx.add(FxEvent(FxEvent.STAR, -1, t, null, null))
            }
        }
        if (missCursor >= notes.size && activeHolds.isEmpty() && t >= lastEnd + 0.6) {
            roundClear(t)
        }
    }

    private fun roundClear(t: Double) {
        roundsCleared = max(roundsCleared, round)
        if (round == 1 && stars < 3) {
            stars = 3
        }
        fx.add(FxEvent(FxEvent.ROUND, -1, t, null, null))
        state = EngineState.ROUND_CLEAR
        listener.onRoundClear(round)
    }

    /** Start the next, faster endless round. */
    fun nextRound() {
        if (state != EngineState.ROUND_CLEAR) return
        round++
        resetNotesFrom(Double.NEGATIVE_INFINITY)
        state = EngineState.COUNTDOWN
        resumeAt = startTime
        listener.playFrom(startTime - Timing.ROUND_GAP)
    }

    fun finish() {
        if (state == EngineState.FINISHED) return
        state = EngineState.FINISHED
        listener.stopAudio()
    }

    private fun fail(n: GameNote?, lane: Int, t: Double, touchT: Double) {
        state = EngineState.FAILED
        failNote = n
        failLane = lane
        failTime = t
        failTouchTime = touchT
        failShowTime = if (n != null) n.t - 0.12 else t
        combo = 0
        for (h in activeHolds) {
            awardHoldTicks(h, t)
            h.holding = false
            h.holdEndedAt = t
        }
        activeHolds.clear()
        clearSlides()
        fx.add(FxEvent(if (n != null) FxEvent.FAIL_MISS else FxEvent.FAIL_TAP, lane, t, null, n))
        listener.stopAudio()
        listener.onFail()
    }

    /**
     * Continue after a mistake: play resumes [Timing.REVIVE_REWIND] seconds
     * before it, after a [Timing.REVIVE_COUNTDOWN] countdown.
     */
    fun revive() {
        if (state != EngineState.FAILED) return
        val ref = failNote?.t ?: failTime
        val resume = ref - Timing.REVIVE_REWIND
        resetNotesFrom(ref - 1e-6)
        revivesUsed++
        failNote = null
        failLane = -1
        state = EngineState.COUNTDOWN
        resumeAt = resume
        listener.playFrom(resume - Timing.REVIVE_COUNTDOWN)
    }

    fun pause(t: Double) {
        if (state != EngineState.PLAYING && state != EngineState.COUNTDOWN) return
        pausedAt = if (state == EngineState.COUNTDOWN) resumeAt else t
        // Pausing is not the player's fault: finish any long tile being held.
        for (h in activeHolds) completeHold(h, h.end)
        activeHolds.clear()
        clearSlides()
        state = EngineState.PAUSED
        listener.stopAudio()
    }

    fun resume() {
        if (state != EngineState.PAUSED) return
        state = EngineState.COUNTDOWN
        resumeAt = pausedAt
        listener.playFrom(pausedAt - Timing.PAUSE_COUNTDOWN)
    }

    private fun resetNotesFrom(from: Double) {
        for (n in notes) if (n.t >= from) n.reset()
        activeHolds.clear()
        clearSlides()
        missCursor = 0
        while (missCursor < notes.size && notes[missCursor].state != GameNote.PENDING) missCursor++
        laneCursor.fill(0)
        lastHitByLane.fill(-1e9)
    }

    fun stats(): GameStats {
        val judged = perfect + great + good
        val acc = if (judged == 0) 0.0 else
            (perfect * Judgement.PERFECT.weight + great * Judgement.GREAT.weight + good * Judgement.GOOD.weight) / judged
        return GameStats(
            score = score,
            stars = stars,
            crowns = crowns,
            perfect = perfect,
            great = great,
            good = good,
            maxCombo = maxCombo,
            accuracy = acc,
            roundsCleared = roundsCleared,
            revivesUsed = revivesUsed,
            cleared = roundsCleared >= 1,
        )
    }

    /** True while a finger holds a long tile in [lane]. */
    fun laneHeld(lane: Int): Boolean {
        for (i in activeHolds.indices) if (activeHolds[i].lane == lane && activeHolds[i].holding) return true
        return false
    }

    /** True while the finger [pointerId] is following a slide. */
    fun isSliding(pointerId: Int): Boolean = slotOf(pointerId) >= 0

    companion object {
        /** Most fingers that can follow slides at once. */
        const val MAX_POINTERS = 10
    }
}
