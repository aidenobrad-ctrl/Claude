package com.lanefall.game.gen

import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.sin
import kotlin.math.sqrt

/** In-place radix-2 FFT of a fixed size, with a Hann window helper. */
class Fft(val n: Int) {
    private val levels: Int
    private val cosT = FloatArray(n / 2)
    private val sinT = FloatArray(n / 2)
    private val rev = IntArray(n)
    val window = FloatArray(n)
    val re = FloatArray(n)
    val im = FloatArray(n)

    init {
        require(n >= 2 && (n and (n - 1)) == 0) { "FFT size must be a power of two" }
        var l = 0
        while ((1 shl l) < n) l++
        levels = l
        for (i in 0 until n / 2) {
            cosT[i] = cos(2 * PI * i / n).toFloat()
            sinT[i] = sin(2 * PI * i / n).toFloat()
        }
        for (i in 0 until n) {
            var x = i
            var r = 0
            for (b in 0 until levels) {
                r = (r shl 1) or (x and 1)
                x = x ushr 1
            }
            rev[i] = r
        }
        for (i in 0 until n) window[i] = (0.5 - 0.5 * cos(2 * PI * i / n)).toFloat()
    }

    /** Transforms [re]/[im] in place. */
    fun transform() {
        for (i in 0 until n) {
            val j = rev[i]
            if (j > i) {
                var t = re[i]; re[i] = re[j]; re[j] = t
                t = im[i]; im[i] = im[j]; im[j] = t
            }
        }
        var size = 2
        while (size <= n) {
            val half = size / 2
            val step = n / size
            var i = 0
            while (i < n) {
                var k = 0
                for (j in i until i + half) {
                    val l = j + half
                    val tre = re[l] * cosT[k] + im[l] * sinT[k]
                    val tim = -re[l] * sinT[k] + im[l] * cosT[k]
                    re[l] = re[j] - tre
                    im[l] = im[j] - tim
                    re[j] += tre
                    im[j] += tim
                    k += step
                }
                i += size
            }
            size *= 2
        }
    }

    /**
     * Windowed magnitude spectrum of [src] starting at [start] (samples before
     * 0 or after the end read as silence). Writes n/2+1 bins into [out].
     */
    fun magnitudes(src: FloatArray, start: Int, out: FloatArray) {
        for (i in 0 until n) {
            val idx = start + i
            re[i] = if (idx >= 0 && idx < src.size) src[idx] * window[i] else 0f
            im[i] = 0f
        }
        transform()
        for (k in 0..n / 2) out[k] = sqrt(re[k] * re[k] + im[k] * im[k])
    }
}
