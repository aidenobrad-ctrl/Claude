package com.lanefall.game.gen

import com.lanefall.game.core.Chart
import com.lanefall.game.core.ChartSet
import com.lanefall.game.core.Difficulty
import com.lanefall.game.core.LANES
import com.lanefall.game.core.NoteSpec
import com.lanefall.game.core.NoteType
import com.lanefall.game.core.tileSeconds
import kotlin.math.abs
import kotlin.math.floor
import kotlin.math.max
import kotlin.math.min
import kotlin.math.pow
import kotlin.random.Random

/** Maps between seconds and (fractional) beat positions on a tracked beat grid. */
class BeatGrid(val beats: DoubleArray, val beatLen: Double, val downbeatPhase: Int) {
    fun pos(t: Double): Double {
        if (beats.size < 2) return t / beatLen
        if (t <= beats[0]) return (t - beats[0]) / beatLen
        val n = beats.size - 1
        if (t >= beats[n]) return n + (t - beats[n]) / beatLen
        var lo = 0
        var hi = n
        while (hi - lo > 1) {
            val m = (lo + hi) ushr 1
            if (beats[m] <= t) lo = m else hi = m
        }
        return lo + (t - beats[lo]) / (beats[lo + 1] - beats[lo])
    }

    fun time(p: Double): Double {
        if (beats.size < 2) return p * beatLen
        if (p <= 0) return beats[0] + p * beatLen
        val n = beats.size - 1
        if (p >= n) return beats[n] + (p - n) * beatLen
        val i = floor(p).toInt()
        return beats[i] + (p - i) * (beats[i + 1] - beats[i])
    }

    fun isBeat(p: Double) = abs(p - Math.round(p)) < 1e-6
    fun isDownbeat(p: Double) = isBeat(p) && Math.floorMod(Math.round(p) - downbeatPhase, 4L) == 0L
}

/**
 * Turns musical events and a beat grid into playable charts for every difficulty.
 *
 * Harder levels are harder because tiles fall faster and sit exactly on the
 * melody's own rhythm (sixteenths, triplets, off-beats), not because extra
 * tiles are added: Hard and Expert get about as many tiles as Normal in every
 * stretch of the song, and the extra precision goes on the notes you can hear.
 */
object ChartBuilder {
    /** Bump when the generator changes so stored charts can be rebuilt. */
    const val VERSION = 2

    /** Hard and Expert match Normal's tile count over windows of this many beats. */
    private const val WINDOW_BEATS = 8.0

    class Params(
        /** Straight grid steps per beat. */
        val subdiv: Int,
        /** Also snap to eighth-note triplets, for swing and shuffle rhythms. */
        val triplets: Boolean,
        val minGap: Double,
        val minGapBeats: Double,
        /** How strongly tiles are pulled onto the beat rather than the melody's own rhythm. */
        val metricWeight: Double,
        /** Preference for pitched notes that ring (the tune) over short hits. */
        val melodyWeight: Double,
        /** Tiles allowed per window as a multiple of Normal's (0 = no cap). */
        val budget: Double,
        /** Leave out weak off-beat ticks that are not part of the tune (hi-hats). */
        val skipTicks: Boolean,
        val doubleThresh: Double,
        val doubleOnlyDownbeats: Boolean,
        val doubleEveryBeats: Double,
        val doubleHolds: Boolean,
        val holdMinBeats: Double,
        val gapHoldChance: Double,
        val holdOverlap: Boolean,
        val slideMax: Int,
        val slideEveryBeats: Double,
    )

    fun params(d: Difficulty): Params = when (d) {
        Difficulty.EASY -> Params(1, false, 0.42, 1.0, 1.0, 0.1, 0.0, false, 9.0, true, 999.0, false, 2.0, 0.6, false, 0, 999.0)
        Difficulty.NORMAL -> Params(2, false, 0.25, 0.5, 1.0, 0.2, 0.0, false, 0.95, true, 8.0, false, 1.5, 0.5, false, 3, 8.0)
        Difficulty.HARD -> Params(4, true, 0.15, 0.25, 0.55, 0.35, 1.0, true, 0.95, false, 4.0, true, 1.5, 0.4, true, 4, 6.0)
        Difficulty.EXPERT -> Params(4, true, 0.11, 0.25, 0.45, 0.4, 1.0, true, 0.95, false, 4.0, true, 1.5, 0.35, true, 4, 4.0)
    }

    private class Cand(
        var t: Double,
        val gp: Double,
        val strength: Double,
        val pitch: Double,
        val sustain: Double,
        val chord: Int,
        val priority: Double,
    ) {
        var end = 0.0
        var hold = false
        var double = false
        var slideGroup = -1
        var slideSeg = 0
        var slideLen = 0
        var slideDir = 0
        /** Added to keep a beat going through a stretch with no tiles. */
        var fill = false
    }

    fun buildAll(
        events: List<MusicEvent>,
        grid: BeatGrid,
        bpm: Double,
        duration: Double,
        energyAt: (Double) -> Double,
        seed: Long,
    ): ChartSet {
        val normal = build(Difficulty.NORMAL, events, grid, bpm, duration, energyAt, seed)
        val charts = Difficulty.entries.associateWith {
            if (it == Difficulty.NORMAL) normal else build(it, events, grid, bpm, duration, energyAt, seed, normal)
        }
        return ChartSet(VERSION, bpm, charts)
    }

    fun build(
        diff: Difficulty,
        events: List<MusicEvent>,
        grid: BeatGrid,
        bpm: Double,
        duration: Double,
        energyAt: (Double) -> Double,
        seed: Long,
        /** Normal's chart for the same song; Hard and Expert match its tile count. */
        reference: Chart? = null,
    ): Chart {
        val p = params(diff)
        val rng = Random(seed * 31 + diff.ordinal)
        val beatLen = 60.0 / bpm
        val effGap = max(p.minGap, p.minGapBeats * beatLen)
        val endLimit = duration - 0.4
        val travel = diff.baseTravel * (120.0 / bpm).pow(0.25).coerceIn(0.88, 1.12)
        // Time one tile covers on screen: the next tile in the same lane must start after it.
        val tileT = tileSeconds(travel)

        fun metric(gp: Double): Double = when {
            grid.isDownbeat(gp) -> 0.35
            grid.isBeat(gp) -> 0.2
            abs(gp * 2 - Math.round(gp * 2)) < 1e-6 -> 0.08
            else -> 0.0
        }

        // 1. Snap events to this difficulty's grid; keep the strongest per slot.
        //    Slots are keyed in twelfths of a beat so straight and triplet
        //    positions never collide.
        val slots = HashMap<Long, Cand>()
        for (e in events) {
            val bp = grid.pos(e.t)
            var gp = Math.round(bp * p.subdiv).toDouble() / p.subdiv
            var err = abs(bp - gp)
            if (p.triplets) {
                val tp = Math.round(bp * 3).toDouble() / 3
                val te = abs(bp - tp)
                if (te + 0.03 < err) { gp = tp; err = te }
            }
            val gt = grid.time(gp)
            if (gt < 0.15 || gt > endLimit) continue
            if (p.skipTicks && !grid.isBeat(gp) && e.tonal < 0.6 && e.strength < 1.0) continue
            val key = Math.round(gp * 12)
            val melodic = if (e.pitch.isNaN()) 0.0 else min(1.0, e.sustain / (0.5 * beatLen))
            val pri = e.strength * (0.4 + 0.6 * e.tonal) + p.metricWeight * metric(gp) +
                p.melodyWeight * melodic - err * 1.2 + (e.chord - 1) * 0.15
            val old = slots[key]
            if (old == null || pri > old.priority) {
                slots[key] = Cand(gt, gp, e.strength, e.pitch, max(0.0, e.sustain - (gt - e.t)), e.chord, pri)
            }
        }

        // 2. Thin to the difficulty's spacing, strongest first. Spacing is measured
        //    on the beat grid so small wobbles in tracked beats do not matter.
        //    Hard and Expert also stop at Normal's tile count in each window, so
        //    they keep the notes that matter most instead of adding more.
        val windowCap: Map<Long, Int>? = if (p.budget > 0) {
            val ref = reference ?: build(Difficulty.NORMAL, events, grid, bpm, duration, energyAt, seed)
            ref.notes.groupingBy { window(grid.pos(it.t)) }.eachCount()
                .mapValues { (_, n) -> Math.round(n * p.budget).toInt() }
        } else null
        val used = HashMap<Long, Int>()
        val gapBeats = effGap / beatLen - 0.02
        val chosen = ArrayList<Cand>()
        val positions = java.util.TreeSet<Double>()
        for (c in slots.values.sortedByDescending { it.priority }) {
            val lo = positions.lower(c.gp + 1e-9)
            val hi = positions.ceiling(c.gp - 1e-9)
            if (lo != null && c.gp - lo < gapBeats) continue
            if (hi != null && hi - c.gp < gapBeats) continue
            if (windowCap != null) {
                val w = window(c.gp)
                if ((used[w] ?: 0) >= (windowCap[w] ?: 0)) continue
                used[w] = (used[w] ?: 0) + 1
            }
            positions.add(c.gp)
            chosen.add(c)
        }

        // 3. Keep a beat going through audible stretches that have no tiles for
        //    two beats or more, so the board never goes empty.
        val firstBeat = max(0.0, Math.ceil(grid.pos(0.3)))
        val lastBeat = floor(grid.pos(endLimit))
        val present = positions.toList()
        var b = firstBeat
        while (b <= lastBeat) {
            val t = grid.time(b)
            if (energyAt(t) >= 0.12 && !hasNear(present, b, 1.0 + 1e-6)) {
                val near = nearestEvent(events, t)
                chosen.add(Cand(t, b, 0.15, near?.pitch ?: Double.NaN, 0.0, 1, 0.15 + metric(b)).also { it.fill = true })
            }
            b += 1.0
        }
        chosen.sortBy { it.t }

        // 5. Slides from quick runs that keep moving in one pitch direction.
        var group = 0
        if (p.slideMax >= 3) {
            var lastSlide = -1e9
            var i = 0
            while (i < chosen.size) {
                var j = i
                var dir = 0
                while (j + 1 < chosen.size && j - i + 1 < p.slideMax) {
                    val a = chosen[j]
                    val nb = chosen[j + 1]
                    val gap = nb.t - a.t
                    if (gap > max(0.5 * beatLen, 0.2) + 1e-6 || gap > 0.36) break
                                        val d = nb.pitch - a.pitch
                    if (d.isNaN() || abs(d) < 0.5) break
                    val s = if (d > 0) 1 else -1
                    if (dir == 0) dir = s else if (s != dir) break
                    j++
                }
                val len = j - i + 1
                if (len >= 3 && chosen[i].t - lastSlide >= p.slideEveryBeats * beatLen) {
                    for (k in i..j) {
                        chosen[k].slideGroup = group
                        chosen[k].slideSeg = k - i
                        chosen[k].slideLen = len
                        chosen[k].slideDir = dir
                    }
                    group++
                    lastSlide = chosen[j].t
                    i = j + 1
                } else {
                    i++
                }
            }
        }

        // 4. Long tiles for notes that ring, and for long gaps over sustained sound.
        //    Easy/Normal: a strong sustained note swallows weaker notes under it.
        //    Hard/Expert: other lanes keep playing under a long tile (two hands).
        val minHold = p.holdMinBeats * beatLen
        val release = max(0.12, 0.25 * beatLen)
        val minLen = max(0.5 * beatLen, minHold - 0.5 * beatLen) - 1e-6
        val maxConcurrent = if (diff == Difficulty.EXPERT) 2 else 1
        val holdEnds = ArrayList<Double>()
        val removed = BooleanArray(chosen.size)
        for (i in chosen.indices) {
            if (removed[i]) continue
            val c = chosen[i]
            if (c.slideGroup >= 0) continue
            var nextI = i + 1
            while (nextI < chosen.size && removed[nextI]) nextI++
            val nextT = if (nextI < chosen.size) chosen[nextI].t else endLimit
            val gapNext = nextT - c.t
            var len = 0.0
            if (c.sustain >= minHold * 0.9) {
                len = min(c.sustain, (if (p.holdOverlap) 8 else 4) * beatLen)
            } else if (gapNext >= 2 * minHold && energyAt(c.t + gapNext * 0.5) > 0.25 && rng.nextDouble() < p.gapHoldChance) {
                len = gapNext
            }
            if (len <= 0) continue
            var maxLen: Double
            if (p.holdOverlap) {
                if (holdEnds.count { it > c.t - 0.05 } >= maxConcurrent || c.priority < 0.45) continue
                maxLen = len
            } else {
                // Notes that would sit under this long tile.
                var j = nextI
                val inside = ArrayList<Int>()
                while (j < chosen.size && chosen[j].t < c.t + len + release) {
                    if (!removed[j]) inside.add(j)
                    j++
                }
                val absorb = inside.isNotEmpty() && inside.size <= 6 &&
                    inside.all { chosen[it].priority <= c.priority + 0.05 && !grid.isDownbeat(chosen[it].gp) && chosen[it].slideGroup < 0 }
                maxLen = if (absorb) {
                    val after = if (j < chosen.size) chosen[j].t else endLimit
                    min(len, after - c.t - release)
                } else {
                    min(len, gapNext - release)
                }
                val endPos = floor(grid.pos(c.t + maxLen) * 2) / 2
                if (absorb && grid.time(endPos) - c.t >= minLen) for (k in inside) removed[k] = true
            }
            val endPos = floor(grid.pos(c.t + maxLen) * 2) / 2
            val end = min(grid.time(endPos), endLimit)
            if (end - c.t >= minLen) {
                c.hold = true
                c.end = end
                holdEnds.add(end)
            }
        }
        if (removed.any { it }) {
            val kept = chosen.filterIndexed { k, _ -> !removed[k] }
            chosen.clear()
            chosen.addAll(kept)
        }

        // 6. Doubles on strong accents.
        var lastDouble = -1e9
        for (i in chosen.indices) {
            val c = chosen[i]
            if (c.slideGroup >= 0) continue
            if (c.hold && !p.doubleHolds) continue
            val power = c.strength + (c.chord - 1) * 0.25
            if (power < p.doubleThresh) continue
            if (p.doubleOnlyDownbeats && !grid.isDownbeat(c.gp)) continue
            if (!p.doubleOnlyDownbeats && !grid.isBeat(c.gp)) continue
            if (c.t - lastDouble < p.doubleEveryBeats * beatLen) continue
            val prevT = if (i > 0) chosen[i - 1].t else -1e9
            val nextT = if (i + 1 < chosen.size) chosen[i + 1].t else 1e9
            val room = if (p.doubleOnlyDownbeats) 1.4 else 1.0
            if (c.t - prevT < effGap * room - 1e-6 || nextT - c.t < effGap * room - 1e-6) continue
            c.double = true
            lastDouble = c.t
        }

        // A double is two tiles, and fill beats count too. Where a window ends up
        // past Normal's tile count, drop its weakest single taps to make room,
        // or failing that, a double.
        if (windowCap != null) {
            val byWindow = chosen.groupBy { window(it.gp) }
            val drop = HashSet<Cand>()
            for ((w, list) in byWindow) {
                val cap = windowCap[w] ?: 0
                var tiles = list.size + list.count { it.double }
                if (tiles <= cap) continue
                val spare = list.filter { !it.fill && !it.double && !it.hold && it.slideGroup < 0 }.sortedBy { it.priority }
                for (c in spare) { if (tiles <= cap) break; drop.add(c); tiles-- }
                for (c in list.filter { it.double }.sortedBy { it.strength }) { if (tiles <= cap) break; c.double = false; tiles-- }
            }
            if (drop.isNotEmpty()) chosen.removeAll(drop)
        }

        // 7. Lanes: follow the melody's direction (higher notes to the right, a
        //    repeated note on the same key when there is room), and never let two
        //    tiles in one lane overlap on screen at this level's speed.
        val busyUntil = DoubleArray(LANES) { -1e9 }
        val freeAt = DoubleArray(LANES) { -1e9 }
        var prevLane = rng.nextInt(LANES)
        var prevPitch = Double.NaN
        var prevT = -1e9
        val out = ArrayList<NoteSpec>()
        val jackGap = max(0.2, effGap * 1.2)

        fun free(l: Int, t: Double) = l in 0 until LANES && busyUntil[l] < t - 0.06 && t >= freeAt[l]
        fun place(l: Int, t: Double, end: Double) { freeAt[l] = max(end, t + tileT) + 0.02 }

        var i = 0
        while (i < chosen.size) {
            val c = chosen[i]
            if (c.slideGroup >= 0 && c.slideSeg == 0) {
                val k = c.slideLen
                val chain = chosen.subList(i, i + k)
                val starts = if (c.slideDir > 0) (0..LANES - k).toList() else (k - 1 until LANES).toList()
                val want = prevLane + c.slideDir
                val start = starts
                    .filter { s -> chain.indices.all { m -> free(s + m * c.slideDir, chain[m].t) } }
                    .minByOrNull { abs(it - want) + rng.nextDouble() * 0.5 }
                if (start != null) {
                    for (m in chain.indices) {
                        val lane = start + m * c.slideDir
                        val n = chain[m]
                        out.add(NoteSpec(n.t, lane, NoteType.SLIDE, n.t, n.slideGroup, m))
                        place(lane, n.t, n.t)
                    }
                    prevLane = start + (k - 1) * c.slideDir
                    prevPitch = chain.last().pitch.takeUnless { it.isNaN() } ?: prevPitch
                    prevT = chain.last().t
                    i += k
                    continue
                }
                // No room for the chain: fall back to taps.
                for (n in chain) { n.slideGroup = -1 }
            }

            val gap = c.t - prevT
            var desired: Int
            val d = c.pitch - prevPitch
            val repeat = !d.isNaN() && abs(d) < 0.5
            desired = if (d.isNaN()) {
                prevLane + if (rng.nextBoolean()) 1 else -1
            } else if (repeat) {
                prevLane
            } else {
                val step = if (abs(d) >= 7) 2 else 1
                prevLane + (if (d > 0) step else -step)
            }
            if (desired > LANES - 1) desired = max(0, prevLane - 1 - rng.nextInt(2))
            if (desired < 0) desired = min(LANES - 1, prevLane + 1 + rng.nextInt(2))

            val order = (0 until LANES).sortedBy { abs(it - desired) + rng.nextDouble() * 0.3 }
            val lane = order.firstOrNull { l -> free(l, c.t) && (repeat || !(l == prevLane && gap < jackGap)) }
                ?: order.firstOrNull { l -> free(l, c.t) }
            if (lane == null) { i++; continue }

            val type = if (c.hold) NoteType.HOLD else NoteType.TAP
            val end = if (c.hold) c.end else c.t
            out.add(NoteSpec(c.t, lane, type, end))
            if (c.hold) busyUntil[lane] = end
            place(lane, c.t, end)

            if (c.double) {
                val partners = listOf(lane + 2, lane - 2, LANES - 1 - lane, lane + 3, lane - 3)
                val partner = partners.firstOrNull { it != lane && free(it, c.t) && (!c.hold || busyUntil[it] < c.t) }
                if (partner != null) {
                    out.add(NoteSpec(c.t, partner, type, end))
                    if (c.hold) busyUntil[partner] = end
                    place(partner, c.t, end)
                }
            }
            prevLane = lane
            if (!c.pitch.isNaN()) prevPitch = c.pitch
            prevT = c.t
            i++
        }

        val notes = sanitize(out)
        return Chart(diff, bpm, travel, duration, notes)
    }

    /** Drops anything that would overlap in one lane and sorts by time. */
    fun sanitize(notes: List<NoteSpec>): List<NoteSpec> {
        val keep = ArrayList<NoteSpec>()
        val badGroups = HashSet<Int>()
        for (lane in 0 until LANES) {
            var lastEnd = -1e9
            for (n in notes.filter { it.lane == lane }.sortedBy { it.t }) {
                if (n.t < lastEnd + 0.06) {
                    if (n.type == NoteType.SLIDE) badGroups.add(n.group)
                    continue
                }
                keep.add(n)
                lastEnd = if (n.type == NoteType.HOLD) n.end else n.t
            }
        }
        // A slide with a dropped segment becomes plain taps.
        val fixed = keep.map {
            if (it.type == NoteType.SLIDE && it.group in badGroups) NoteSpec(it.t, it.lane) else it
        }
        return fixed.sortedWith(compareBy({ it.t }, { it.lane }))
    }

    private fun window(beatPos: Double): Long = floor(beatPos / WINDOW_BEATS).toLong()

    private fun hasNear(sorted: List<Double>, x: Double, r: Double): Boolean {
        var lo = 0
        var hi = sorted.size
        while (lo < hi) {
            val m = (lo + hi) ushr 1
            if (sorted[m] < x - r) lo = m + 1 else hi = m
        }
        return lo < sorted.size && sorted[lo] <= x + r
    }

    private fun nearestEvent(events: List<MusicEvent>, t: Double): MusicEvent? {
        var best: MusicEvent? = null
        var bd = Double.MAX_VALUE
        for (e in events) {
            if (e.pitch.isNaN()) continue
            val d = abs(e.t - t)
            if (d < bd) { bd = d; best = e }
            if (e.t > t + 5) break
        }
        return best
    }
}
