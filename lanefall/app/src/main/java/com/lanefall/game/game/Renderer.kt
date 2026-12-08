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
import com.lanefall.game.core.HIT_LINE_FRACTION
import com.lanefall.game.core.Judgement
import com.lanefall.game.core.LANES
import com.lanefall.game.core.NoteType
import com.lanefall.game.core.TILE_HEIGHT_FRACTION
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.floor
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sin
import kotlin.random.Random

/**
 * Lanefall's board in the classic falling-piano-tile style: solid black tiles
 * that fill their lane, on a bright backdrop that drifts through three colour
 * moods as the song plays. Tapped tiles turn pale and keep falling. Nothing is
 * allocated per frame.
 */
class Renderer(private val density: Float) {
    var width = 1
        private set
    var height = 1
        private set
    val laneW get() = width / LANES.toFloat()
    val hitY get() = height * HIT_LINE_FRACTION
    val tileH get() = height * TILE_HEIGHT_FRACTION
    val pauseRect = RectF()

    // Backdrop moods (top, middle, bottom). Original palette.
    private val moods = arrayOf(
        intArrayOf(Color.rgb(30, 34, 104), Color.rgb(92, 52, 160), Color.rgb(206, 92, 168)),
        intArrayOf(Color.rgb(12, 60, 118), Color.rgb(36, 124, 178), Color.rgb(104, 206, 214)),
        intArrayOf(Color.rgb(64, 22, 88), Color.rgb(158, 52, 116), Color.rgb(246, 146, 98)),
    )
    private val moodPaints = Array(moods.size) { Paint() }
    private val lanePaint = Paint().apply { color = Color.argb(70, 255, 255, 255) }
    private val hitBand = Paint()
    private val hitLine = Paint().apply { color = Color.argb(110, 255, 255, 255) }
    private val pressPaint = Paint()
    private val holdGlow = Paint(Paint.ANTI_ALIAS_FLAG)
    private val fill = Paint(Paint.ANTI_ALIAS_FLAG)
    private val stroke = Paint(Paint.ANTI_ALIAS_FLAG).apply { style = Paint.Style.STROKE }
    private val text = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        color = Color.WHITE
        textAlign = Paint.Align.CENTER
        typeface = Typeface.create(Typeface.DEFAULT, Typeface.BOLD)
    }
    private val small = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        color = Color.WHITE
        textAlign = Paint.Align.CENTER
        typeface = Typeface.create(Typeface.DEFAULT, Typeface.BOLD)
    }
    private val rect = RectF()
    private val path = Path()
    private val starPath = Path()

    // Tile colours.
    private val tileBody = Color.rgb(14, 14, 22)
    private val tileEdge = Color.rgb(60, 62, 88)
    private val startBlue = Color.rgb(66, 160, 255)
    private val holdBlue = Color.rgb(140, 216, 255)
    private val gold = Color.rgb(255, 214, 96)
    private val red = Color.rgb(255, 58, 78)

    // Drifting sparkles and soft light circles.
    private val sparkX = FloatArray(50)
    private val sparkY = FloatArray(50)
    private val sparkS = FloatArray(50)
    private val orbX = FloatArray(12)
    private val orbY = FloatArray(12)
    private val orbR = FloatArray(12)
    private val orbA = IntArray(12)

    // Particles.
    private val pMax = 320
    private val px = FloatArray(pMax); private val py = FloatArray(pMax)
    private val pvx = FloatArray(pMax); private val pvy = FloatArray(pMax)
    private val plife = FloatArray(pMax); private val pcol = IntArray(pMax)
    private var pNext = 0
    private val rng = Random(3)

    // HUD animation state.
    private var lastJudge: Judgement? = null
    private var judgeAge = 10f
    private var starFlash = 10f
    private var roundFlash = 10f
    private var holdSparkTimer = 0

    /** Per note: start time of the next note in the same lane (caps tile height). */
    private var nextInLane = DoubleArray(0)

    fun setSize(w: Int, h: Int) {
        width = max(1, w); height = max(1, h)
        val hf = height.toFloat()
        for (i in moods.indices) {
            moodPaints[i].shader = LinearGradient(0f, 0f, 0f, hf, moods[i], floatArrayOf(0f, 0.55f, 1f), Shader.TileMode.CLAMP)
        }
        val hy = hitY
        hitBand.shader = LinearGradient(0f, hy - 28 * density, 0f, hy, Color.argb(0, 255, 255, 255), Color.argb(46, 255, 255, 255), Shader.TileMode.CLAMP)
        pressPaint.shader = LinearGradient(0f, hy, 0f, hy - hf * 0.5f, Color.argb(90, 255, 255, 255), Color.argb(0, 255, 255, 255), Shader.TileMode.CLAMP)
        holdGlow.shader = LinearGradient(0f, hy, 0f, hy - tileH * 1.1f, Color.argb(235, 140, 216, 255), Color.argb(0, 140, 216, 255), Shader.TileMode.CLAMP)
        lanePaint.strokeWidth = max(1f, density)
        text.textSize = hf * 0.06f
        small.textSize = hf * 0.022f
        for (i in sparkX.indices) {
            sparkX[i] = rng.nextFloat() * width
            sparkY[i] = rng.nextFloat() * height
            sparkS[i] = (0.7f + rng.nextFloat() * 1.6f) * density
        }
        for (i in orbX.indices) {
            orbX[i] = rng.nextFloat() * width
            orbY[i] = rng.nextFloat() * height
            orbR[i] = (24 + rng.nextFloat() * 70) * density
            orbA[i] = 10 + rng.nextInt(18)
        }
        val r = 22 * density
        pauseRect.set(12 * density, 22 * density, 12 * density + 2 * r, 22 * density + 2 * r)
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
        val prog = e.progressAt(e.displayTime(clock)).toFloat().coerceIn(0f, 1f)

        drawBackdrop(c, e, prog, dt, pps)
        for (l in 1 until LANES) c.drawLine(l * lw, 0f, l * lw, h, lanePaint)
        for (l in 0 until LANES) if (pressed[l]) c.drawRect(l * lw, hy - h * 0.5f, (l + 1) * lw, h, pressPaint)
        c.drawRect(0f, hy - 28 * density, w, hy, hitBand)
        c.drawRect(0f, hy - density, w, hy + density, hitLine)

        // Tiles.
        val notes = e.notes
        val topTime = disp + hy / pps + 0.2
        val bottomTime = disp - (h - hy) / pps - 0.4
        val pad = max(1f, density * 1.2f)
        val first = lowerBound(notes, bottomTime - 8.0)
        // Slide ribbons under the tiles.
        for (i in first until notes.size) {
            val n = notes[i]
            if (n.t > topTime) break
            val nx = n.slideNext ?: continue
            val y1 = (hy - (n.t - disp) * pps).toFloat() - tileH * 0.5f
            val y2 = (hy - (nx.t - disp) * pps).toFloat() - tileH * 0.5f
            fill.color = Color.WHITE
            fill.alpha = if (n.state == GameNote.PENDING || nx.state == GameNote.PENDING) 90 else 30
            fill.strokeWidth = lw * 0.16f
            fill.strokeCap = Paint.Cap.ROUND
            c.drawLine((n.lane + 0.5f) * lw, y1, (nx.lane + 0.5f) * lw, y2, fill)
        }
        for (i in first until notes.size) {
            val n = notes[i]
            if (n.t > topTime) break
            if (n.end < bottomTime) continue
            drawNote(c, e, n, disp, clock, pps, lw, pad)
        }

        // Start tile.
        if (e.state == EngineState.READY) {
            val l = e.startLane
            rect.set(l * lw + pad, hy - tileH, (l + 1) * lw - pad, hy)
            val pulse = 0.5f + 0.5f * sin(clock * 5).toFloat()
            fill.color = startBlue
            fill.alpha = (200 + 55 * pulse).toInt()
            c.drawRoundRect(rect, 4 * density, 4 * density, fill)
            stroke.color = Color.WHITE
            stroke.alpha = (120 + 120 * pulse).toInt()
            stroke.strokeWidth = 2.5f * density
            c.drawRoundRect(rect, 4 * density, 4 * density, stroke)
            stroke.alpha = 255
            small.textSize = h * 0.028f
            small.color = Color.WHITE
            c.drawText("START", rect.centerX(), rect.centerY() + small.textSize * 0.35f, small)
            small.textSize = h * 0.022f
            small.setShadowLayer(6 * density, 0f, 0f, Color.argb(140, 0, 0, 0))
            c.drawText("Tap the blue tile to begin", w / 2, hy + h * 0.08f, small)
            small.clearShadowLayer()
        }

        // Mistake marker: a red tile where an empty lane was tapped.
        if (e.state == EngineState.FAILED) {
            val flash = 0.5f + 0.5f * sin(clock * 14).toFloat()
            if (e.failNote == null && e.failLane >= 0) {
                val y = (hy - (e.failTouchTime - disp) * pps).toFloat()
                rect.set(e.failLane * lw + pad, y - tileH * 0.5f, (e.failLane + 1) * lw - pad, y + tileH * 0.5f)
                fill.color = red
                fill.alpha = (150 + 105 * flash).toInt()
                c.drawRoundRect(rect, 4 * density, 4 * density, fill)
            }
            fill.color = red; fill.alpha = 36
            c.drawRect(0f, 0f, w, h, fill)
        }

        updateParticles(c, dt)
        consumeFx(e, disp, pps, lw)
        drawHud(c, e, clock, dt, fps, showFps, prog)
    }

    private fun drawBackdrop(c: Canvas, e: GameEngine, prog: Float, dt: Float, pps: Float) {
        val w = width.toFloat()
        val h = height.toFloat()
        // Each round walks through the moods; the last fifth of each third blends into the next.
        val pos = prog * moods.size + (e.round - 1)
        val idx = floor(pos).toInt()
        val frac = pos - idx
        val a = Math.floorMod(idx, moods.size)
        val b = (a + 1) % moods.size
        moodPaints[a].alpha = 255
        c.drawRect(0f, 0f, w, h, moodPaints[a])
        val blend = ((frac - 0.8f) / 0.2f).coerceIn(0f, 1f)
        if (blend > 0f) {
            moodPaints[b].alpha = (255 * blend).toInt()
            c.drawRect(0f, 0f, w, h, moodPaints[b])
        }
        // Soft light circles rise slowly; sparkles fall with the tiles.
        fill.color = Color.WHITE
        for (i in orbX.indices) {
            orbY[i] -= dt * 10 * density
            if (orbY[i] < -orbR[i]) { orbY[i] = h + orbR[i]; orbX[i] = rng.nextFloat() * w }
            fill.alpha = orbA[i]
            c.drawCircle(orbX[i], orbY[i], orbR[i], fill)
        }
        val drift = if (e.state == EngineState.PLAYING) dt * pps * 0.08f else dt * 6 * density
        for (i in sparkX.indices) {
            sparkY[i] += drift * (sparkS[i] / density)
            if (sparkY[i] > h) { sparkY[i] -= h; sparkX[i] = rng.nextFloat() * w }
            fill.alpha = (70 + 50 * sparkS[i] / density).toInt().coerceAtMost(190)
            c.drawCircle(sparkX[i], sparkY[i], sparkS[i], fill)
        }
    }

    /** A solid black tile with a faint top edge. */
    private fun blackTile(c: Canvas, failed: Boolean) {
        val r = 4 * density
        fill.color = if (failed) red else tileBody
        fill.alpha = 250
        c.drawRoundRect(rect, r, r, fill)
        if (!failed) {
            fill.color = tileEdge
            fill.alpha = 255
            c.drawRect(rect.left + r, rect.top + density, rect.right - r, rect.top + 3 * density, fill)
        }
    }

    /** A tapped tile: a white flash, then pale glass that keeps falling. */
    private fun pressedTile(c: Canvas, age: Float) {
        val r = 4 * density
        fill.color = Color.WHITE
        fill.alpha = if (age < 0.12f) (230 - 1400 * age).toInt().coerceIn(60, 230) else 60
        c.drawRoundRect(rect, r, r, fill)
    }

    private fun drawNote(c: Canvas, e: GameEngine, n: GameNote, disp: Double, clock: Double, pps: Float, lw: Float, pad: Float) {
        val hy = hitY
        val left = n.lane * lw + pad
        val right = (n.lane + 1) * lw - pad
        val cx = (left + right) / 2
        var bottom = (hy - (n.t - disp) * pps).toFloat()
        val failedHere = e.state == EngineState.FAILED && e.failNote === n
        // Blink the tile that was missed.
        if (failedHere && sin(clock * 14) < -0.3) return
        when (n.type) {
            NoteType.HOLD -> {
                var top = (hy - (n.end - disp) * pps).toFloat() - tileH * 0.25f
                val holding = n.holding
                if (holding || (n.state == GameNote.HIT && !n.holdComplete && n.holdEndedAt.isNaN())) bottom = min(bottom, hy)
                if (n.state == GameNote.HIT && !holding) {
                    // Released or finished: what's left turns pale.
                    val endY = if (n.holdEndedAt.isNaN()) bottom else (hy - (n.holdEndedAt - disp) * pps).toFloat()
                    rect.set(left, top, right, endY)
                    if (rect.height() > 0) pressedTile(c, 1f)
                    return
                }
                if (bottom - top < tileH * 0.6f) top = bottom - tileH * 0.6f
                rect.set(left, top, right, bottom)
                blackTile(c, failedHere)
                // The string the note follows, and the ring you press.
                val ringY = if (holding) hy - lw * 0.17f else bottom - tileH * 0.3f
                fill.color = holdBlue
                fill.alpha = if (holding) 255 else 170
                val sw = (if (holding) 4f else 3f) * density
                if (ringY - (top + 10 * density) > 0) c.drawRect(cx - sw / 2, top + 10 * density, cx + sw / 2, ringY, fill)
                if (holding) {
                    rect.set(left, max(top, hy - tileH * 1.1f), right, hy)
                    c.drawRoundRect(rect, 4 * density, 4 * density, holdGlow)
                    fill.color = Color.WHITE
                    fill.alpha = 255
                    c.drawCircle(cx, ringY, lw * 0.11f, fill)
                    holdSparkTimer++
                    if (holdSparkTimer % 3 == 0) emit(cx, hy, 2, holdBlue, 0.6f)
                } else {
                    stroke.color = Color.WHITE
                    stroke.alpha = 230
                    stroke.strokeWidth = 3 * density
                    c.drawCircle(cx, ringY, lw * 0.11f, stroke)
                    fill.color = holdBlue
                    fill.alpha = 255
                    c.drawCircle(cx, ringY, lw * 0.045f, fill)
                }
            }
            else -> {
                if (n.state == GameNote.MISSED) return
                val next = if (n.index < nextInLane.size) nextInLane[n.index] else Double.MAX_VALUE
                val maxH = if (next == Double.MAX_VALUE) tileH else ((next - n.t) * pps).toFloat() - 3 * density
                val th = max(tileH * 0.35f, min(tileH, maxH))
                rect.set(left, bottom - th, right, bottom)
                if (n.state == GameNote.HIT) {
                    pressedTile(c, (disp - n.hitAt).toFloat())
                    return
                }
                blackTile(c, failedHere)
                if (n.type == NoteType.SLIDE) {
                    val nx = n.slideNext
                    val pv = n.slidePrev
                    val dir = when {
                        nx != null -> nx.lane - n.lane
                        pv != null -> n.lane - pv.lane
                        else -> 0
                    }
                    drawChevron(c, rect.centerX(), rect.centerY(), lw * 0.15f, dir, Color.WHITE)
                }
            }
        }
    }

    private fun drawChevron(c: Canvas, cx: Float, cy: Float, s: Float, dir: Int, color: Int) {
        stroke.color = color
        stroke.alpha = 235
        stroke.strokeWidth = 4 * density
        stroke.strokeCap = Paint.Cap.ROUND
        stroke.strokeJoin = Paint.Join.ROUND
        path.reset()
        if (dir >= 0) {
            path.moveTo(cx - s * 0.5f, cy - s); path.lineTo(cx + s * 0.5f, cy); path.lineTo(cx - s * 0.5f, cy + s)
        } else {
            path.moveTo(cx + s * 0.5f, cy - s); path.lineTo(cx - s * 0.5f, cy); path.lineTo(cx + s * 0.5f, cy + s)
        }
        c.drawPath(path, stroke)
        stroke.strokeCap = Paint.Cap.BUTT
        stroke.strokeJoin = Paint.Join.MITER
    }

    private fun consumeFx(e: GameEngine, disp: Double, pps: Float, lw: Float) {
        if (e.fx.isEmpty()) return
        for (f in e.fx) {
            when (f.kind) {
                FxEvent.HIT -> {
                    val n = f.note
                    val y = if (n != null) min(hitY, (hitY - (n.t - disp) * pps).toFloat()) - tileH * 0.3f else hitY
                    val color = if (n?.type == NoteType.HOLD) holdBlue else Color.WHITE
                    emit((f.lane + 0.5f) * lw, y, if (f.judgement == Judgement.PERFECT) 14 else 8, color, 1f)
                    lastJudge = f.judgement
                    judgeAge = 0f
                }
                FxEvent.HOLD_DONE -> emit((f.lane + 0.5f) * lw, hitY, 18, gold, 1.2f)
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
            val sp = (120 + rng.nextFloat() * 360) * density * power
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
            c.drawCircle(px[i], py[i], 2.6f * density, fill)
        }
    }

    private fun drawHud(c: Canvas, e: GameEngine, clock: Double, dt: Float, fps: Float, showFps: Boolean, prog: Float) {
        val w = width.toFloat()
        val h = height.toFloat()

        // Progress bar along the top, with the three stars sitting on it.
        val barH = 5 * density
        fill.color = Color.argb(60, 255, 255, 255)
        c.drawRect(0f, 0f, w, barH, fill)
        fill.color = gold
        c.drawRect(0f, 0f, w * prog, barH, fill)
        val sr = 9 * density
        val flash = if (starFlash < 0.6f) 1f + 0.6f * (1 - starFlash / 0.6f) else 1f
        starFlash += dt
        for (i in 0 until 3) {
            val sx = (w * (i + 1) / 3f).coerceIn(sr + 6 * density, w - sr - 6 * density)
            val sy = barH + sr * 0.6f
            val on = i < e.stars
            fill.color = Color.argb(110, 0, 0, 0)
            drawStar(c, sx, sy + density, sr * 1.12f)
            fill.color = if (on) gold else Color.argb(150, 255, 255, 255)
            drawStar(c, sx, sy, if (on && i == e.stars - 1) sr * flash else sr)
        }

        // Score.
        text.textSize = h * 0.06f
        text.color = Color.WHITE
        text.setShadowLayer(8 * density, 0f, 2 * density, Color.argb(130, 0, 0, 0))
        c.drawText(e.score.toString(), w / 2, h * 0.105f, text)
        text.clearShadowLayer()

        // Crowns in endless rounds.
        if (e.crowns > 0 || e.round > 1) {
            val cy = h * 0.135f
            val cr = 10 * density
            for (i in 0 until 3) {
                fill.color = if (i < e.crowns) gold else Color.argb(110, 255, 255, 255)
                drawCrown(c, w / 2 + (i - 1) * cr * 2.8f, cy, cr)
            }
            small.color = Color.WHITE
            small.alpha = 220
            c.drawText("Round ${e.round}", w / 2, cy + cr * 2.8f, small)
        }

        // Judgement and combo.
        judgeAge += dt
        small.setShadowLayer(6 * density, 0f, 0f, Color.argb(150, 0, 0, 0))
        if (lastJudge != null && judgeAge < 0.5f) {
            val j = lastJudge!!
            val a = (1 - judgeAge / 0.5f).coerceIn(0f, 1f)
            val scale = 1f + 0.3f * (1 - min(1f, judgeAge / 0.12f))
            small.textSize = h * 0.034f * scale
            small.color = when (j) {
                Judgement.PERFECT -> gold
                Judgement.GREAT -> holdBlue
                Judgement.GOOD -> Color.WHITE
            }
            small.alpha = (255 * a).toInt()
            c.drawText(j.label, w / 2, hitY - h * 0.26f, small)
            small.textSize = h * 0.022f
        }
        if (e.combo >= 5) {
            small.color = Color.WHITE
            small.alpha = 220
            c.drawText("×${e.combo}", w / 2, hitY - h * 0.215f, small)
        }
        small.clearShadowLayer()

        // Countdown.
        val cd = e.countdownLeft(clock)
        if (cd > 0.0) {
            val n = kotlin.math.ceil(cd).toInt()
            val frac = (cd - floor(cd)).toFloat()
            text.textSize = h * 0.13f * (0.8f + 0.4f * frac)
            text.alpha = 255
            if (n >= 1) {
                text.setShadowLayer(16 * density, 0f, 3 * density, Color.argb(150, 0, 0, 0))
                c.drawText(n.toString(), w / 2, h * 0.45f, text)
                text.clearShadowLayer()
            }
            text.textSize = h * 0.06f
        }
        roundFlash += dt
        if (roundFlash < 1.6f || e.state == EngineState.ROUND_CLEAR) {
            val a = if (e.state == EngineState.ROUND_CLEAR) 1f else (1 - roundFlash / 1.6f).coerceIn(0f, 1f)
            small.textSize = h * 0.036f
            small.color = gold
            small.alpha = (255 * a).toInt()
            small.setShadowLayer(8 * density, 0f, 2 * density, Color.argb(150, 0, 0, 0))
            val label = if (e.roundsCleared <= 1) "Song cleared!" else "Round ${e.roundsCleared} cleared!"
            c.drawText(label, w / 2, h * 0.36f, small)
            small.clearShadowLayer()
            small.textSize = h * 0.022f
        }

        // Pause button.
        if (e.state == EngineState.PLAYING || e.state == EngineState.COUNTDOWN || e.state == EngineState.READY) {
            fill.color = Color.argb(70, 0, 0, 0)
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
            small.color = Color.WHITE
            small.alpha = 200
            c.drawText("${fps.toInt()} fps", w - 10 * density, h * 0.05f, small)
            small.textAlign = Paint.Align.CENTER
        }
        small.color = Color.WHITE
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
