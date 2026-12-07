package com.lanefall.game.gen

import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.exp
import kotlin.math.roundToInt
import kotlin.math.sin

/** Tap-along timing calibration: a click track and the maths to turn taps into an offset. */
object Calibration {
    const val SAMPLE_RATE = 44100
    const val BPM = 100.0
    const val CLICKS = 24
    const val FIRST = 1.0

    val clickTimes: List<Double> = List(CLICKS) { FIRST + it * 60.0 / BPM }

    /** Stereo 16-bit click track; every fourth click is higher. */
    fun clickTrack(): ShortArray {
        val secs = clickTimes.last() + 1.5
        val out = ShortArray((secs * SAMPLE_RATE).toInt() * 2)
        for ((k, t) in clickTimes.withIndex()) {
            val f = if (k % 4 == 0) 1760.0 else 1320.0
            val s0 = (t * SAMPLE_RATE).toInt()
            for (i in 0 until (0.06 * SAMPLE_RATE).toInt()) {
                val x = i.toDouble() / SAMPLE_RATE
                val v = (sin(2 * PI * f * x) * exp(-x * 60) * 0.7 * 32767).toInt().toShort()
                val idx = (s0 + i) * 2
                if (idx + 1 < out.size) { out[idx] = v; out[idx + 1] = v }
            }
        }
        return out
    }

    /**
     * Offset in ms from tap times (seconds on the audio clock): the median of each
     * tap's distance to its nearest click, ignoring the first taps and wild ones.
     * Returns null until there are enough good taps.
     */
    fun estimateOffsetMs(taps: List<Double>, minTaps: Int = 8): Int? {
        val diffs = taps.mapNotNull { tap ->
            val c = clickTimes.minByOrNull { abs(it - tap) } ?: return@mapNotNull null
            val d = tap - c
            if (abs(d) < 0.28) d else null
        }.drop(2)
        if (diffs.size < minTaps) return null
        val sorted = diffs.sorted()
        val med = sorted[sorted.size / 2]
        val close = sorted.filter { abs(it - med) < 0.06 }
        return (close.average() * 1000).roundToInt()
    }
}
