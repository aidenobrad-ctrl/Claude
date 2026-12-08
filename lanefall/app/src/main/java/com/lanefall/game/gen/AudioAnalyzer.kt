package com.lanefall.game.gen

import kotlin.math.abs
import kotlin.math.exp
import kotlin.math.floor
import kotlin.math.ln
import kotlin.math.log2
import kotlin.math.max
import kotlin.math.min
import kotlin.math.pow
import kotlin.math.roundToInt
import kotlin.math.sqrt

/** A note-like event found in the audio (or written in a built-in song). */
class MusicEvent(
    val t: Double,
    /** Roughly 0..1.5; how hard the onset hits compared with the rest of the song. */
    val strength: Double,
    /** Estimated pitch as a MIDI note number (fractional), or NaN if unknown. */
    val pitch: Double,
    /** Seconds the note keeps sounding after it starts (0 if it does not ring). */
    val sustain: Double,
    /** Notes struck together (chords in built-in songs; 1 for analysed audio). */
    val chord: Int = 1,
    /**
     * Share of the onset below 2 kHz, 0..1. Melody notes, bass and kicks score
     * high; hi-hats and other bright ticks score low.
     */
    val tonal: Double = 1.0,
)

class Analysis(
    val duration: Double,
    val bpm: Double,
    val beats: DoubleArray,
    val downbeatPhase: Int,
    val events: List<MusicEvent>,
    /** Loudness per analysis frame, 0..1. */
    val loudness: FloatArray,
    val frameRate: Double,
) {
    fun energyAt(t: Double): Double {
        if (loudness.isEmpty()) return 0.0
        val c = (t * frameRate).roundToInt()
        val w = (0.12 * frameRate).roundToInt()
        var s = 0.0
        var n = 0
        for (f in max(0, c - w)..min(loudness.size - 1, c + w)) { s += loudness[f]; n++ }
        return if (n == 0) 0.0 else s / n
    }
}

/**
 * Finds onsets, tempo, beats, pitch and note lengths in mono 16-bit PCM.
 * Works at [SAMPLE_RATE]; resample before calling.
 */
object AudioAnalyzer {
    const val SAMPLE_RATE = 22050
    private const val N = 1024
    private const val HOP = 256
    /** Offsets the centred analysis frames so onset times match the audio. */
    private const val ONSET_BIAS = 0.011

    fun analyze(pcm: ShortArray, progress: (Float) -> Unit = {}): Analysis {
        val sr = SAMPLE_RATE.toDouble()
        val duration = pcm.size / sr
        val fr = sr / HOP
        val frames = pcm.size / HOP + 1
        val fft = Fft(N)
        val buf = FloatArray(N)
        val mag = FloatArray(N / 2 + 1)
        val prev = FloatArray(N / 2 + 1)
        val low = FloatArray(frames)
        val mid = FloatArray(frames)
        val high = FloatArray(frames)
        val rms = FloatArray(frames)
        val binHz = sr / N
        val lowTop = (200 / binHz).toInt()
        val midTop = (2000 / binHz).toInt()

        for (f in 0 until frames) {
            val start = f * HOP - N / 2
            var e = 0.0
            for (i in 0 until N) {
                val idx = start + i
                val v = if (idx in pcm.indices) pcm[idx] / 32768f else 0f
                buf[i] = v
                if (i >= N / 2 - HOP / 2 && i < N / 2 + HOP / 2) e += v * v
            }
            rms[f] = sqrt(e / HOP).toFloat()
            fft.magnitudes(buf, 0, mag)
            var l = 0f; var m = 0f; var h = 0f
            for (k in 1..N / 2) {
                val lm = ln(1f + 60f * mag[k])
                val d = lm - prev[k]
                if (d > 0 && f > 0) {
                    when {
                        k <= lowTop -> l += d
                        k <= midTop -> m += d
                        else -> h += d
                    }
                }
                prev[k] = lm
            }
            low[f] = l; mid[f] = m; high[f] = h
            if (f % 2000 == 0) progress(0.5f * f / frames)
        }

        // Onset strength envelope.
        val env = FloatArray(frames) { low[it] * 1.2f + mid[it] + high[it] * 0.6f }
        val smooth = FloatArray(frames)
        for (f in 0 until frames) {
            val a = env[max(0, f - 1)]; val b = env[f]; val c = env[min(frames - 1, f + 1)]
            smooth[f] = 0.25f * a + 0.5f * b + 0.25f * c
        }
        val p95 = percentile(smooth, 0.95).coerceAtLeast(1e-6f)
        val rmsMax = percentile(rms, 0.98).coerceAtLeast(1e-6f)
        val loud = FloatArray(frames) { (rms[it] / rmsMax).coerceIn(0f, 1f) }

        // Peak picking with an adaptive threshold.
        val peaks = ArrayList<Int>()
        var last = -100
        val wait = (0.045 * fr).roundToInt()
        for (f in 1 until frames - 1) {
            val v = smooth[f]
            if (v < 0.07f * p95) continue
            var isMax = true
            for (g in max(0, f - 3)..min(frames - 1, f + 3)) if (smooth[g] > v) { isMax = false; break }
            if (!isMax) continue
            var s = 0f; var n = 0
            for (g in max(0, f - 12)..min(frames - 1, f + 4)) { s += smooth[g]; n++ }
            if (v < s / n + 0.06f * p95) continue
            var lmax = 0f
            for (g in max(0, f - 1)..min(frames - 1, f + 4)) lmax = max(lmax, loud[g])
            if (lmax < 0.02f) continue
            if (f - last < wait) {
                if (peaks.isNotEmpty() && v > smooth[peaks.last()]) { peaks[peaks.size - 1] = f; last = f }
                continue
            }
            peaks.add(f); last = f
        }
        progress(0.6f)

        // Tempo from the autocorrelation of the onset envelope.
        val hp = FloatArray(frames)
        run {
            val w = (fr * 0.5).roundToInt()
            var sum = 0.0
            for (f in 0 until frames) {
                sum += smooth[f]
                if (f - 2 * w - 1 >= 0) sum -= smooth[f - 2 * w - 1]
                val center = f - w
                if (center >= 0) {
                    val cnt = min(f, 2 * w) + 1
                    hp[center] = max(0f, smooth[center] - (sum / cnt).toFloat())
                }
            }
        }
        val bpm = estimateTempo(hp, fr)
        val period = 60.0 / bpm * fr
        progress(0.7f)

        // Beat tracking by dynamic programming.
        val beatFrames = trackBeats(hp, period)
        val beats = extendGrid(beatFrames.map { it / fr + ONSET_BIAS }, 60.0 / bpm, duration)

        // Downbeat phase: which beat of four carries the most low-end weight.
        var bestPhase = 0
        var bestSum = -1.0
        for (ph in 0 until 4) {
            var s = 0.0
            var i = ph
            while (i < beats.size) {
                val f = ((beats[i] - ONSET_BIAS) * fr).roundToInt()
                for (g in max(0, f - 2)..min(frames - 1, f + 2)) s += low[g] * 1.5 + smooth[g] * 0.5
                i += 4
            }
            if (s > bestSum) { bestSum = s; bestPhase = ph }
        }
        progress(0.75f)

        // Pitch and length for each onset.
        val events = ArrayList<MusicEvent>(peaks.size)
        val pfft = Fft(4096)
        val pbuf = FloatArray(4096)
        val pmag = FloatArray(2049)
        val salience = FloatArray(MIDI_HI - MIDI_LO + 1)
        for ((i, f) in peaks.withIndex()) {
            val t = f / fr + ONSET_BIAS
            val startSample = (t * sr).toInt() + (0.02 * sr).toInt()
            val pitch = estimatePitch(pcm, startSample, pfft, pbuf, pmag, salience)
            val strength = (smooth[f] / p95).toDouble().coerceIn(0.0, 1.5)
            val window = min(2.5, duration - t - 0.1)
            val sustain = if (strength >= 0.25 && window > 0.3 && !pitch.isNaN()) {
                estimateSustain(pcm, t, window, pitch, fft, buf, mag)
            } else 0.0
            var lm = 0f; var hi = 0f
            for (g in max(0, f - 1)..min(frames - 1, f + 1)) { lm += low[g] * 1.2f + mid[g]; hi += high[g] * 0.6f }
            val tonal = if (lm + hi > 0f) (lm / (lm + hi)).toDouble() else 1.0
            events.add(MusicEvent(max(0.0, t), strength, pitch, sustain, tonal = tonal))
            if (i % 50 == 0) progress(0.75f + 0.25f * i / max(1, peaks.size))
        }
        progress(1f)
        // The high band spans far more FFT bins, so raw shares sit low; scale them
        // so this song's more tonal onsets read near 1 and bright ticks well below.
        val ref = events.map { it.tonal }.sorted().let { if (it.isEmpty()) 1.0 else it[(it.size * 3) / 4] }
        val scaled = if (ref > 1e-6) events.map {
            MusicEvent(it.t, it.strength, it.pitch, it.sustain, it.chord, (it.tonal / ref).coerceIn(0.0, 1.0))
        } else events
        return Analysis(duration, bpm, beats, bestPhase, scaled, loud, fr)
    }

    private const val MIDI_LO = 45  // A2
    private const val MIDI_HI = 93  // A6

    private fun estimateTempo(env: FloatArray, fr: Double): Double {
        val minLag = floor(60.0 / 200 * fr).toInt()
        val maxLag = (60.0 / 55 * fr).toInt() + 1
        val n = env.size
        if (n < maxLag * 3) return 120.0
        val ac = DoubleArray(maxLag * 3 + 2)
        for (lag in 1 until ac.size) {
            if (lag >= n) break
            var s = 0.0
            for (f in 0 until n - lag) s += env[f] * env[f + lag]
            ac[lag] = s / (n - lag)
        }
        var best = -1.0
        var bestLag = (60.0 / 120 * fr)
        for (lag in minLag..maxLag) {
            val bpm = 60.0 * fr / lag
            val prior = exp(-0.5 * (log2(bpm / 118.0) / 0.75).pow(2))
            var s = ac[lag]
            if (2 * lag < ac.size) s += 0.5 * ac[2 * lag]
            if (3 * lag < ac.size) s += 0.25 * ac[3 * lag]
            if (lag / 2 >= 1) s += 0.25 * ac[lag / 2]
            s *= prior
            if (s > best) {
                best = s
                // Parabolic refinement of the peak.
                val y0 = ac[lag - 1]; val y1 = ac[lag]; val y2 = ac[lag + 1]
                val denom = y0 - 2 * y1 + y2
                val off = if (abs(denom) > 1e-12) (0.5 * (y0 - y2) / denom).coerceIn(-0.5, 0.5) else 0.0
                bestLag = lag + off
            }
        }
        var bpm = 60.0 * fr / bestLag
        while (bpm < 70) bpm *= 2
        while (bpm > 190) bpm /= 2
        return bpm
    }

    private fun trackBeats(env: FloatArray, period: Double): List<Int> {
        val n = env.size
        if (n == 0) return emptyList()
        var mean = 0.0
        for (v in env) mean += v
        mean /= n
        var sd = 0.0
        for (v in env) sd += (v - mean) * (v - mean)
        sd = sqrt(sd / n).coerceAtLeast(1e-9)
        // Local score: onset envelope smoothed over a small window.
        val w = max(1, (period / 16).roundToInt())
        val kernel = DoubleArray(2 * w + 1) { exp(-0.5 * ((it - w).toDouble() / w * 2).pow(2)) }
        val local = DoubleArray(n)
        for (f in 0 until n) {
            var s = 0.0
            for (g in -w..w) {
                val idx = f + g
                if (idx in 0 until n) s += env[idx] * kernel[g + w]
            }
            local[f] = s / sd
        }
        val cum = DoubleArray(n)
        val back = IntArray(n) { -1 }
        val tight = 100.0
        val lo = max(1, (period / 2).roundToInt())
        val hi = (period * 2).roundToInt()
        val cost = DoubleArray(hi + 1) { if (it == 0) 0.0 else -tight * ln(it / period).pow(2) }
        for (f in 0 until n) {
            var best = Double.NEGATIVE_INFINITY
            var arg = -1
            for (tau in max(0, f - hi)..f - lo) {
                val s = cum[tau] + cost[f - tau]
                if (s > best) { best = s; arg = tau }
            }
            if (arg >= 0 && best > 0) {
                cum[f] = local[f] + best
                back[f] = arg
            } else {
                cum[f] = local[f]
            }
        }
        // Last beat: the latest local maximum of the cumulative score that is strong enough.
        val maxima = ArrayList<Int>()
        for (f in 1 until n - 1) if (cum[f] > cum[f - 1] && cum[f] >= cum[f + 1]) maxima.add(f)
        if (maxima.isEmpty()) return emptyList()
        val med = maxima.map { cum[it] }.sorted()[maxima.size / 2]
        var end = maxima.last()
        for (k in maxima.indices.reversed()) if (cum[maxima[k]] >= 0.5 * med) { end = maxima[k]; break }
        val out = ArrayList<Int>()
        var f = end
        while (f >= 0) {
            out.add(f)
            f = back[f]
        }
        out.reverse()
        return out
    }

    /** Fills the beat list out to the start and end of the song at the tempo period. */
    fun extendGrid(detected: List<Double>, beatLen: Double, duration: Double): DoubleArray {
        val out = ArrayList<Double>()
        if (detected.isEmpty()) {
            var t = 0.0
            while (t <= duration) { out.add(t); t += beatLen }
            return out.toDoubleArray()
        }
        var t = detected.first()
        val pre = ArrayList<Double>()
        while (t - beatLen >= -beatLen * 0.25) { t -= beatLen; pre.add(t) }
        pre.reverse()
        out.addAll(pre.map { max(0.0, it) })
        out.addAll(detected)
        t = detected.last()
        while (t + beatLen <= duration) { t += beatLen; out.add(t) }
        return out.toDoubleArray()
    }

    private fun estimatePitch(
        pcm: ShortArray, start: Int, fft: Fft, buf: FloatArray, mag: FloatArray, sal: FloatArray,
    ): Double {
        val n = fft.n
        var energy = 0.0
        for (i in 0 until n) {
            val idx = start + i
            val v = if (idx in pcm.indices) pcm[idx] / 32768f else 0f
            buf[i] = v
            energy += v * v
        }
        if (energy / n < 1e-7) return Double.NaN
        fft.magnitudes(buf, 0, mag)
        // Compress and whiten so one loud low partial does not dominate.
        for (k in mag.indices) mag[k] = sqrt(mag[k])
        val binHz = SAMPLE_RATE.toDouble() / n
        var best = 0f
        var bestI = -1
        for (m in MIDI_LO..MIDI_HI) {
            val f0 = 440.0 * 2.0.pow((m - 69) / 12.0)
            var s = 0f
            var w = 1f
            for (h in 1..5) {
                val bin = f0 * h / binHz
                if (bin >= mag.size - 2) break
                s += w * peakAround(mag, bin)
                w *= 0.7f
            }
            // Penalise octave-below candidates that only explain even partials.
            val half = f0 * 0.5 / binHz
            if (half > 1) s -= 0.4f * peakAround(mag, half)
            sal[m - MIDI_LO] = s
            if (s > best) { best = s; bestI = m - MIDI_LO }
        }
        if (bestI < 0) return Double.NaN
        val y0 = if (bestI > 0) sal[bestI - 1] else sal[bestI]
        val y2 = if (bestI < sal.size - 1) sal[bestI + 1] else sal[bestI]
        val y1 = sal[bestI]
        val d = y0 - 2 * y1 + y2
        val off = if (abs(d) > 1e-9f) (0.5f * (y0 - y2) / d).coerceIn(-0.5f, 0.5f) else 0f
        return MIDI_LO + bestI + off.toDouble()
    }

    private fun peakAround(mag: FloatArray, bin: Double): Float {
        val c = bin.roundToInt()
        var m = 0f
        for (k in max(0, c - 1)..min(mag.size - 1, c + 1)) if (mag[k] > m) m = mag[k]
        return m
    }

    /** How long the detected pitch keeps sounding, up to [gap] seconds. */
    private fun estimateSustain(
        pcm: ShortArray, t: Double, gap: Double, pitch: Double, fft: Fft, buf: FloatArray, mag: FloatArray,
    ): Double {
        val sr = SAMPLE_RATE.toDouble()
        val f0 = 440.0 * 2.0.pow((pitch - 69) / 12.0)
        val binHz = sr / fft.n
        val bins = intArrayOf((f0 / binHz).roundToInt(), (2 * f0 / binHz).roundToInt())
        fun bandEnergy(time: Double): Float {
            val start = (time * sr).toInt() - fft.n / 2
            for (i in 0 until fft.n) {
                val idx = start + i
                buf[i] = if (idx in pcm.indices) pcm[idx] / 32768f else 0f
            }
            fft.magnitudes(buf, 0, mag)
            var s = 0f
            for (b in bins) for (k in max(1, b - 1)..min(mag.size - 1, b + 1)) s += mag[k]
            return s
        }
        val ref = max(bandEnergy(t + 0.05), bandEnergy(t + 0.09))
        if (ref <= 1e-6f) return 0.0
        val step = 0.08
        var time = t + 0.12
        var lastAbove = t + 0.09
        var misses = 0
        while (time < t + gap) {
            if (bandEnergy(time) >= 0.3f * ref) { lastAbove = time; misses = 0 } else if (++misses >= 2) break
            time += step
        }
        return min(gap, lastAbove - t + step / 2)
    }

    private fun percentile(a: FloatArray, q: Double): Float {
        if (a.isEmpty()) return 0f
        val c = a.copyOf()
        c.sort()
        return c[min(c.size - 1, (q * (c.size - 1)).toInt())]
    }
}
