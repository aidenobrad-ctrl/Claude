package com.lanefall.game.gen

import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.sin
import kotlin.math.sqrt

/**
 * Streams interleaved PCM in, and collects a mono 16-bit copy at
 * [AudioAnalyzer.SAMPLE_RATE] for analysis. Low-passes before decimating.
 */
class MonoResampler(private val srcRate: Int, private val channels: Int) {
    private val dstRate = AudioAnalyzer.SAMPLE_RATE
    private val step = srcRate.toDouble() / dstRate
    private var pos = 0.0          // position of next output sample, in source samples
    private var srcIndex = 0L      // index of the next incoming source frame
    private var prev = 0f
    private var out = ShortArray(1 shl 16)
    private var size = 0
    private val filter = if (srcRate > dstRate * 1.05) Biquad.lowPass(srcRate.toDouble(), dstRate * 0.45) else null
    private val filter2 = filter?.copy()

    val samples: Int get() = size

    /** Adds [frames] frames of interleaved samples scaled to -1..1. */
    fun push(data: FloatArray, frames: Int) {
        for (f in 0 until frames) {
            var m = 0f
            for (c in 0 until channels) m += data[f * channels + c]
            m /= channels
            if (filter != null) m = filter2!!.process(filter.process(m))
            // Emit every output sample that falls between the previous frame and this one.
            val cur = srcIndex.toDouble()
            while (pos <= cur) {
                val frac = (pos - (cur - 1)).toFloat()
                val v = if (srcIndex == 0L) m else prev + (m - prev) * frac
                append(v)
                pos += step
            }
            prev = m
            srcIndex++
        }
    }

    private fun append(v: Float) {
        if (size == out.size) out = out.copyOf(out.size * 2)
        val s = (v * 32767f).toInt().coerceIn(-32768, 32767)
        out[size++] = s.toShort()
    }

    fun result(): ShortArray = out.copyOf(size)

    class Biquad(val b0: Float, val b1: Float, val b2: Float, val a1: Float, val a2: Float) {
        private var x1 = 0f; private var x2 = 0f; private var y1 = 0f; private var y2 = 0f
        fun process(x: Float): Float {
            val y = b0 * x + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2
            x2 = x1; x1 = x; y2 = y1; y1 = y
            return y
        }
        fun copy() = Biquad(b0, b1, b2, a1, a2)

        companion object {
            fun lowPass(sr: Double, fc: Double): Biquad {
                val w = 2 * PI * fc / sr
                val q = 1 / sqrt(2.0)
                val alpha = sin(w) / (2 * q)
                val c = cos(w)
                val a0 = 1 + alpha
                return Biquad(
                    ((1 - c) / 2 / a0).toFloat(), ((1 - c) / a0).toFloat(), ((1 - c) / 2 / a0).toFloat(),
                    (-2 * c / a0).toFloat(), ((1 - alpha) / a0).toFloat(),
                )
            }
        }
    }

    companion object {
        /** Convenience for whole buffers of interleaved 16-bit audio. */
        fun fromShorts(pcm: ShortArray, channels: Int, rate: Int): ShortArray {
            val r = MonoResampler(rate, channels)
            val chunk = 4096
            val buf = FloatArray(chunk * channels)
            var i = 0
            val frames = pcm.size / channels
            while (i < frames) {
                val n = minOf(chunk, frames - i)
                for (k in 0 until n * channels) buf[k] = pcm[i * channels + k] / 32768f
                r.push(buf, n)
                i += n
            }
            return r.result()
        }
    }
}
