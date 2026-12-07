package com.lanefall.game.game

import android.graphics.Canvas
import android.graphics.Color
import android.graphics.LinearGradient
import android.graphics.Paint
import android.graphics.Path
import android.graphics.RectF
import android.graphics.Shader
import android.graphics.Typeface
import com.lanefall.game.core.EngineState
import com.lanefall.game.core.FxEvent
import com.lanefall.game.core.GameEngine
import com.lanefall.game.core.GameNote
import com.lanefall.game.core.Judgement
import com.lanefall.game.core.LANES
import com.lanefall.game.core.NoteType
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sin
import kotlin.random.Random

/** Lanefall's look: a night-sky board with neon glass tiles. Allocation-free per frame. */
class Renderer(private val density: Float) {
    var width = 1
        private set
    var height = 1
        private set
    val laneW get() = width / LANES.toFloat()
    val hitY get() = height * 0.80f
    val tileH get() = height * 0.17f
    val pauseRect = RectF()

    private val bgPaint = Paint()
    private val lanePaint = Paint().apply { color = Color.argb(28, 255, 255, 255); strokeWidth = 1f }
    private val hitLinePaint = Paint(Paint.ANTI_ALIAS_FLAG)
    private val fill = Paint(Paint.ANTI_ALIAS_FLAG)
    private val stroke = Paint(Paint.ANTI_ALIAS_FLAG).apply { style = Paint.Style.STROKE }
    private val glowPaint = Paint(Paint.ANTI_ALIAS_FLAG)
    private val text = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        color = Color.WHITE
        textAlign = Paint.Align.CENTER
        typeface = Typeface.create(Typeface.DEFAULT, Typeface.BOLD)
    }
    private val small = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        color = Color.argb(200, 255, 255, 255)
        textAlign = Paint.Align.CENTER
        typeface = Typeface.create(Typeface.DEFAULT, Typeface.BOLD)
    }
    private val rect = RectF()
    private val path = Path()
    private val starPath = Path()
    private var pressGlow: LinearGradient? = null
    private val pressPaint = Paint()

    // Palette.
    private val cyan = Color.rgb(108, 243, 255)
    private val violet = Color.rgb(140, 108, 255)
    private val pink = Color.rgb(255, 95, 210)
    private val amber = Color.rgb(255, 193, 94)
    private val red = Color.rgb(255, 64, 96)
    private val tileBody = Color.rgb(20, 24, 52)
    private val tileTop = Color.rgb(36, 42, 88)

    // Background stars.
    private val starX = FloatArray(60)
    private val starY = FloatArray(60)
    private val starS = FloatArray(60)

    // Particles.
    private val pMax = 320
    private val px = FloatArray(pMax); private val py = FloatArray(pMax)
    private val pvx = FloatArray(pMax); private val pvy = FloatArray(pMax)
    private val plife = FloatArray(pMax); private val pcol = IntArray(pMax)
    private var pNext = 0
    private val rng = Random(3)

    // Judgement popup.
    private var lastJudge: Judgement? = null
    private var judgeAge = 10f
    private var starFlash = 10f
    private var roundFlash = 10f
    private var holdSparkTimer = 0f

    /** Per-note: start time of the next note in the same lane (for tile heights). */
    private var nextInLane = DoubleArray(0)

    fun setSize(w: Int, h: Int) {
        width = max(1, w); height = max(1, h)
        bgPaint.shader = LinearGradient(
            0f, 0f, 0f, height.toFloat(),
            intArrayOf(Color.rgb(8, 10, 34), Color.rgb(22, 14, 56), Color.rgb(48, 12, 64)),
            floatArrayOf(0f, 0.6f, 1f), Shader.TileMode.CLAMP,
        )
        hitLinePaint.shader = LinearGradient(
            0f, 0f, width.toFloat(), 0f,
            intArrayOf(Color.argb(0, 108, 243, 255), Color.argb(170, 108, 243, 255), Color.argb(0, 108, 243, 255)),
            null, Shader.TileMode.CLAMP,
        )
        pressGlow = LinearGradient(0f, hitY, 0f, hitY - height * 0.45f, Color.argb(70, 108, 243, 255), Color.argb(0, 108, 243, 255), Shader.TileMode.CLAMP)
        pressPaint.shader = pressGlow
        text.textSize = height * 0.055f
        small.textSize = height * 0.022f
        for (i in starX.indices) {
            starX[i] = rng.nextFloat() * width
            starY[i] = rng.nextFloat() * height
            starS[i] = (0.6f + rng.nextFloat() * 1.8f) * density
        }
        val r = 22 * density
        pauseRect.set(14 * density, 14 * density + r * 0.2f, 14 * density + 2 * r, 14 * density + 2 * r + r * 0.2f)
    }

    fun bind(engine: GameEngine) {
        val notes = engine.notes
        nextInLane = DoubleArray(notes.size) { Double.MAX_VALUE }
        val last = arrayOfNulls<GameNote>(LANES)
        for (n in notes) {
            last[n.lane]?.let { nextInLane[it.index] = n.t }
            last[n.lane] = n
        }
    }

    /** Pixels per second of song time at the current speed. */
    fun pps(engine: GameEngine) = hitY / engine.travelTime.toFloat()

    fun draw(
        c: Canvas, e: GameEngine, disp: Double, clock: Double, dt: Float,
        pressed: BooleanArray, fps: Float, showFps: Boolean,
    ) {
        val w = width.toFloat()
        val h = height.toFloat()
        val lw = laneW
        val hy = hitY
        val pps = pps(e)

        // Background, drifting stars and lanes.
        c.drawRect(0f, 0f, w, h, bgPaint)
        val drift = if (e.state == EngineState.PLAYING) dt * pps * 0.05f else dt * 4f
        fill.color = Color.WHITE
        for (i in starX.indices) {
            starY[i] += drift * (starS[i] / density) * 0.5f
            if (starY[i] > h) { starY[i] -= h; starX[i] = rng.nextFloat() * w }
            fill.alpha = (60 + 40 * starS[i] / density).toInt().coerceAtMost(160)
            c.drawCircle(starX[i], starY[i], starS[i], fill)
        }
        for (l in 1 until LANES) c.drawLine(l * lw, 0f, l * lw, h, lanePaint)
        for (l in 0 until LANES) if (pressed[l]) c.drawRect(l * lw, hy - h * 0.45f, (l + 1) * lw, h, pressPaint)
        c.drawRect(0f, hy - 1.5f * density, w, hy + 1.5f * density, hitLinePaint)

        // Tiles, earliest last so they draw on top.
        val notes = e.notes
        val topTime = disp + hy / pps + 0.2
        val bottomTime = disp - (h - hy) / pps - 0.4
        val pad = lw * 0.06f
        var first = lowerBound(notes, bottomTime - 8.0)
        // Draw slide ribbons first so tiles sit above them.
        for (i in first until notes.size) {
            val n = notes[i]
            if (n.t > topTime) break
            val nx = n.slideNext ?: continue
            val y1 = (hy - (n.t - disp) * pps).toFloat() - tileH * 0.45f
            val y2 = (hy - (nx.t - disp) * pps).toFloat() - tileH * 0.45f
            fill.color = amber
            fill.alpha = if (n.state == GameNote.PENDING || nx.state == GameNote.PENDING) 110 else 35
            fill.strokeWidth = lw * 0.18f
            fill.strokeCap = Paint.Cap.ROUND
            c.drawLine((n.lane + 0.5f) * lw, y1, (nx.lane + 0.5f) * lw, y2, fill)
        }
        for (i in first until notes.size) {
            val n = notes[i]
            if (n.t > topTime) break
            if (n.end < bottomTime) continue
            drawNote(c, e, n, disp, pps, lw, pad)
        }
        // Double connectors.
        for (i in first until notes.size - 1) {
            val n = notes[i]
            if (n.t > topTime) break
            if (!n.isDouble || n.state != GameNote.PENDING) continue
            val m = notes[i + 1]
            if (!m.isDouble || m.t != n.t) continue
            val y = (hy - (n.t - disp) * pps).toFloat() - tileH * 0.5f
            fill.color = pink; fill.alpha = 150; fill.strokeWidth = 3 * density
            c.drawLine((n.lane + 1) * lw - pad, y, m.lane * lw + pad, y, fill)
        }

        // Start tile.
        if (e.state == EngineState.READY) {
            val l = e.startLane
            rect.set(l * lw + pad, hy - tileH, (l + 1) * lw - pad, hy)
            val pulse = (0.5f + 0.5f * sin(clock * 5).toFloat())
            fill.color = cyan; fill.alpha = (90 + 80 * pulse).toInt()
            c.drawRoundRect(rect, 14 * density, 14 * density, fill)
            stroke.color = Color.WHITE; stroke.strokeWidth = 3 * density
            c.drawRoundRect(rect, 14 * density, 14 * density, stroke)
            small.textSize = h * 0.026f
            small.color = Color.WHITE
            c.drawText("START", rect.centerX(), rect.centerY() + small.textSize * 0.35f, small)
            small.textSize = h * 0.022f
            small.color = Color.argb(200, 255, 255, 255)
            c.drawText("Tap the glowing tile to begin", w / 2, hy + h * 0.08f, small)
        }

        // Mistake marker.
        if (e.state == EngineState.FAILED) {
            val flash = (0.5f + 0.5f * sin(clock * 14).toFloat())
            val fn = e.failNote
            if (fn == null && e.failLane >= 0) {
                val y = (hy - (e.failTouchTime - disp) * pps).toFloat()
                rect.set(e.failLane * lw + pad, y - tileH * 0.5f, (e.failLane + 1) * lw - pad, y + tileH * 0.5f)
                fill.color = red; fill.alpha = (120 + 120 * flash).toInt()
                c.drawRoundRect(rect, 12 * density, 12 * density, fill)
            }
            fill.color = red; fill.alpha = 40
            c.drawRect(0f, 0f, w, h, fill)
        }

        updateParticles(c, dt)
        consumeFx(e, disp, pps, lw)
        drawHud(c, e, clock, dt, fps, showFps)
    }

    private fun drawNote(c: Canvas, e: GameEngine, n: GameNote, disp: Double, pps: Float, lw: Float, pad: Float) {
        val hy = hitY
        val left = n.lane * lw + pad
        val right = (n.lane + 1) * lw - pad
        val radius = 12 * density
        var bottom = (hy - (n.t - disp) * pps).toFloat()
        val failedHere = e.state == EngineState.FAILED && e.failNote === n
        when (n.type) {
            NoteType.HOLD -> {
                var top = (hy - (n.end - disp) * pps).toFloat() - tileH * 0.25f
                val holding = n.holding
                if (holding || (n.state == GameNote.HIT && !n.holdComplete && n.holdEndedAt.isNaN())) bottom = min(bottom, hy)
                if (n.state == GameNote.HIT && !holding) {
                    // Released or finished: fade out what is left.
                    val endY = if (n.holdEndedAt.isNaN()) bottom else (hy - (n.holdEndedAt - disp) * pps).toFloat()
                    rect.set(left, top, right, endY)
                    fill.color = if (n.holdComplete) cyan else Color.GRAY
                    fill.alpha = 40
                    if (rect.height() > 0) c.drawRoundRect(rect, radius, radius, fill)
                    return
                }
                if (bottom - top < tileH * 0.6f) top = bottom - tileH * 0.6f
                rect.set(left, top, right, bottom)
                fill.color = if (failedHere) red else tileBody
                fill.alpha = 235
                c.drawRoundRect(rect, radius, radius, fill)
                // Centre beam.
                val accent = if (n.isDouble) pink else violet
                fill.color = accent
                fill.alpha = if (holding) 255 else 150
                val bw = lw * (if (holding) 0.22f else 0.12f)
                val cx = (left + right) / 2
                rect.set(cx - bw / 2, top + radius, cx + bw / 2, bottom - radius)
                if (rect.height() > 0) c.drawRoundRect(rect, bw / 2, bw / 2, fill)
                rect.set(left, top, right, bottom)
                stroke.color = if (holding) Color.WHITE else accent
                stroke.strokeWidth = (if (holding) 3f else 2.5f) * density
                c.drawRoundRect(rect, radius, radius, stroke)
                // Head.
                fill.color = if (holding) Color.WHITE else accent
                fill.alpha = 255
                c.drawCircle(cx, bottom - tileH * 0.22f, lw * 0.13f, fill)
                if (holding) {
                    holdSparkTimer += 1
                    if (holdSparkTimer % 3 == 0f) emit(cx, hy, 2, accent, 0.6f)
                }
            }
            else -> {
                if (n.state == GameNote.MISSED) return
                val next = if (n.index < nextInLane.size) nextInLane[n.index] else Double.MAX_VALUE
                val maxH = if (next == Double.MAX_VALUE) tileH else ((next - n.t) * pps).toFloat() - 6 * density
                val th = max(tileH * 0.35f, min(tileH, maxH))
                rect.set(left, bottom - th, right, bottom)
                if (n.state == GameNote.HIT) {
                    val age = (disp - n.hitAt).toFloat()
                    if (age < 0.14f) {
                        fill.color = Color.WHITE
                        fill.alpha = (220 * (1 - age / 0.14f)).toInt()
                        c.drawRoundRect(rect, radius, radius, fill)
                    }
                    fill.color = Color.WHITE
                    fill.alpha = 22
                    c.drawRoundRect(rect, radius, radius, fill)
                    return
                }
                val accent = when {
                    n.type == NoteType.SLIDE -> amber
                    n.isDouble -> pink
                    else -> cyan
                }
                fill.color = if (failedHere) red else tileBody
                fill.alpha = 240
                c.drawRoundRect(rect, radius, radius, fill)
                fill.color = tileTop
                fill.alpha = 255
                c.drawRect(left + radius * 0.6f, bottom - th + 3 * density, right - radius * 0.6f, bottom - th + th * 0.28f, fill)
                stroke.color = if (failedHere) Color.WHITE else accent
                stroke.strokeWidth = 2.5f * density
                c.drawRoundRect(rect, radius, radius, stroke)
                if (n.type == NoteType.SLIDE) {
                    val nx = n.slideNext
                    val pv = n.slidePrev
                    val dir = when {
                        nx != null -> nx.lane - n.lane
                        pv != null -> n.lane - pv.lane
                        else -> 0
                    }
                    drawChevron(c, rect.centerX(), rect.centerY(), lw * 0.16f, dir, if (n.isSlideHead) Color.WHITE else amber)
                } else {
                    fill.color = accent
                    fill.alpha = 200
                    c.drawCircle(rect.centerX(), bottom - th * 0.3f, lw * 0.05f, fill)
                }
            }
        }
    }

    private fun drawChevron(c: Canvas, cx: Float, cy: Float, s: Float, dir: Int, color: Int) {
        stroke.color = color
        stroke.strokeWidth = 4 * density
        stroke.strokeCap = Paint.Cap.ROUND
        path.reset()
        if (dir >= 0) {
            path.moveTo(cx - s * 0.5f, cy - s); path.lineTo(cx + s * 0.5f, cy); path.lineTo(cx - s * 0.5f, cy + s)
        } else {
            path.moveTo(cx + s * 0.5f, cy - s); path.lineTo(cx - s * 0.5f, cy); path.lineTo(cx + s * 0.5f, cy + s)
        }
        c.drawPath(path, stroke)
        stroke.strokeCap = Paint.Cap.BUTT
    }

    private fun consumeFx(e: GameEngine, disp: Double, pps: Float, lw: Float) {
        if (e.fx.isEmpty()) return
        for (f in e.fx) {
            when (f.kind) {
                FxEvent.HIT -> {
                    val n = f.note
                    val color = when {
                        n == null -> cyan
                        n.type == NoteType.SLIDE -> amber
                        n.isDouble -> pink
                        n.type == NoteType.HOLD -> violet
                        else -> cyan
                    }
                    val y = if (n != null) min(hitY, (hitY - (n.t - disp) * pps).toFloat()) - tileH * 0.3f else hitY
                    emit((f.lane + 0.5f) * lw, y, if (f.judgement == Judgement.PERFECT) 14 else 8, color, 1f)
                    lastJudge = f.judgement
                    judgeAge = 0f
                }
                FxEvent.HOLD_DONE -> emit((f.lane + 0.5f) * lw, hitY, 16, Color.WHITE, 1.2f)
                FxEvent.STAR -> starFlash = 0f
                FxEvent.ROUND -> roundFlash = 0f
                FxEvent.FAIL_MISS, FxEvent.FAIL_TAP -> emit((f.lane + 0.5f) * lw, hitY, 18, red, 1.3f)
            }
        }
        e.fx.clear()
    }

    private fun emit(x: Float, y: Float, count: Int, color: Int, power: Float) {
        for (k in 0 until count) {
            val i = pNext
            pNext = (pNext + 1) % pMax
            val a = rng.nextFloat() * 2 * PI.toFloat()
            val sp = (120 + rng.nextFloat() * 380) * density * power
            px[i] = x; py[i] = y
            pvx[i] = cos(a) * sp; pvy[i] = sin(a) * sp - 160 * density
            plife[i] = 0.35f + rng.nextFloat() * 0.3f
            pcol[i] = color
        }
    }

    private fun updateParticles(c: Canvas, dt: Float) {
        for (i in 0 until pMax) {
            if (plife[i] <= 0f) continue
            plife[i] -= dt
            px[i] += pvx[i] * dt
            py[i] += pvy[i] * dt
            pvy[i] += 900 * density * dt
            fill.color = pcol[i]
            fill.alpha = (255 * (plife[i] / 0.6f)).toInt().coerceIn(0, 255)
            val s = 2.5f * density
            c.drawRect(px[i] - s, py[i] - s, px[i] + s, py[i] + s, fill)
        }
    }

    private fun drawHud(c: Canvas, e: GameEngine, clock: Double, dt: Float, fps: Float, showFps: Boolean) {
        val w = width.toFloat()
        val h = height.toFloat()
        // Progress bar.
        val prog = e.progressAt(e.displayTime(clock)).toFloat()
        fill.color = Color.argb(40, 255, 255, 255)
        c.drawRect(0f, 0f, w, 4 * density, fill)
        fill.color = cyan
        c.drawRect(0f, 0f, w * prog, 4 * density, fill)

        // Score.
        text.textSize = h * 0.055f
        text.color = Color.WHITE
        text.setShadowLayer(12 * density, 0f, 0f, Color.argb(160, 108, 243, 255))
        c.drawText(e.score.toString(), w / 2, h * 0.085f, text)
        text.clearShadowLayer()

        // Stars then crowns.
        val sy = h * 0.125f
        val sr = h * 0.016f
        val flash = if (starFlash < 0.6f) 1f + 0.5f * (1 - starFlash / 0.6f) else 1f
        starFlash += dt
        for (i in 0 until 3) {
            val cx = w / 2 + (i - 1) * sr * 2.8f
            val on = i < e.stars
            fill.color = if (on) amber else Color.argb(60, 255, 255, 255)
            fill.alpha = if (on) 255 else 60
            drawStar(c, cx, sy, if (on && i == e.stars - 1) sr * flash else sr)
        }
        if (e.crowns > 0 || e.round > 1) {
            val cy = sy + sr * 2.6f
            for (i in 0 until 3) {
                fill.color = if (i < e.crowns) amber else Color.argb(60, 255, 255, 255)
                drawCrown(c, w / 2 + (i - 1) * sr * 2.8f, cy, sr)
            }
            small.color = Color.argb(200, 255, 255, 255)
            c.drawText("Round ${e.round}", w / 2, cy + sr * 2.6f, small)
        }

        // Combo and judgement.
        judgeAge += dt
        if (lastJudge != null && judgeAge < 0.5f) {
            val j = lastJudge!!
            val a = (1 - judgeAge / 0.5f).coerceIn(0f, 1f)
            val scale = 1f + 0.25f * (1 - min(1f, judgeAge / 0.12f))
            small.textSize = h * 0.03f * scale
            small.color = when (j) {
                Judgement.PERFECT -> cyan
                Judgement.GREAT -> violet
                Judgement.GOOD -> Color.rgb(200, 200, 220)
            }
            small.alpha = (255 * a).toInt()
            c.drawText(j.label, w / 2, hitY - h * 0.2f, small)
            small.textSize = h * 0.022f
            small.color = Color.argb(200, 255, 255, 255)
        }
        if (e.combo >= 5) {
            small.alpha = 200
            c.drawText("${e.combo} combo", w / 2, hitY - h * 0.16f, small)
        }

        // Countdown.
        val cd = e.countdownLeft(clock)
        if (cd > 0.0) {
            val n = kotlin.math.ceil(cd).toInt()
            val frac = (cd - kotlin.math.floor(cd)).toFloat()
            text.textSize = h * 0.12f * (0.8f + 0.4f * frac)
            text.alpha = 255
            if (n >= 1) {
                text.setShadowLayer(20 * density, 0f, 0f, Color.argb(200, 108, 243, 255))
                c.drawText(n.toString(), w / 2, h * 0.45f, text)
                text.clearShadowLayer()
            }
            text.textSize = h * 0.055f
        }
        roundFlash += dt
        if (roundFlash < 1.6f || e.state == EngineState.ROUND_CLEAR) {
            val a = if (e.state == EngineState.ROUND_CLEAR) 1f else (1 - roundFlash / 1.6f).coerceIn(0f, 1f)
            small.textSize = h * 0.034f
            small.color = amber
            small.alpha = (255 * a).toInt()
            val label = if (e.roundsCleared <= 1) "Song cleared!" else "Round ${e.roundsCleared} cleared!"
            c.drawText(label, w / 2, h * 0.36f, small)
            small.textSize = h * 0.022f
            small.color = Color.argb(200, 255, 255, 255)
        }

        // Pause button.
        if (e.state == EngineState.PLAYING || e.state == EngineState.COUNTDOWN || e.state == EngineState.READY) {
            fill.color = Color.argb(70, 255, 255, 255)
            c.drawCircle(pauseRect.centerX(), pauseRect.centerY(), pauseRect.width() / 2, fill)
            fill.color = Color.WHITE
            val bw = pauseRect.width() * 0.12f
            val bh = pauseRect.height() * 0.38f
            val cx = pauseRect.centerX(); val cy = pauseRect.centerY()
            c.drawRect(cx - bw * 1.8f, cy - bh / 2, cx - bw * 0.6f, cy + bh / 2, fill)
            c.drawRect(cx + bw * 0.6f, cy - bh / 2, cx + bw * 1.8f, cy + bh / 2, fill)
        }
        if (showFps) {
            small.textAlign = Paint.Align.RIGHT
            small.color = Color.argb(180, 180, 255, 180)
            c.drawText("${fps.toInt()} fps", w - 10 * density, h * 0.04f, small)
            small.textAlign = Paint.Align.CENTER
            small.color = Color.argb(200, 255, 255, 255)
        }
    }

    private fun drawCrown(c: Canvas, cx: Float, cy: Float, s: Float) {
        starPath.reset()
        starPath.moveTo(cx - s, cy + s * 0.6f)
        starPath.lineTo(cx - s, cy - s * 0.4f)
        starPath.lineTo(cx - s * 0.5f, cy + s * 0.05f)
        starPath.lineTo(cx, cy - s * 0.7f)
        starPath.lineTo(cx + s * 0.5f, cy + s * 0.05f)
        starPath.lineTo(cx + s, cy - s * 0.4f)
        starPath.lineTo(cx + s, cy + s * 0.6f)
        starPath.close()
        c.drawPath(starPath, fill)
    }

    private fun drawStar(c: Canvas, cx: Float, cy: Float, r: Float) {
        starPath.reset()
        for (k in 0 until 10) {
            val rr = if (k % 2 == 0) r else r * 0.45f
            val a = -PI / 2 + k * PI / 5
            val x = cx + (rr * cos(a)).toFloat()
            val y = cy + (rr * sin(a)).toFloat()
            if (k == 0) starPath.moveTo(x, y) else starPath.lineTo(x, y)
        }
        starPath.close()
        c.drawPath(starPath, fill)
    }

    private fun lowerBound(notes: List<GameNote>, t: Double): Int {
        var lo = 0
        var hi = notes.size
        while (lo < hi) {
            val m = (lo + hi) ushr 1
            if (notes[m].t < t) lo = m + 1 else hi = m
        }
        return lo
    }
}
