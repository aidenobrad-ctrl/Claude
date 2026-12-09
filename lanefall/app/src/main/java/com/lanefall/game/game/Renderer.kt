package com.lanefall.game.game

import android.graphics.Canvas
import android.graphics.Color
import android.graphics.LinearGradient
import android.graphics.Matrix
import android.graphics.Paint
import android.graphics.Path
import android.graphics.RadialGradient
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
import com.lanefall.game.core.Timing
import kotlin.math.PI
import kotlin.math.atan2
import kotlin.math.ceil
import kotlin.math.cos
import kotlin.math.floor
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sin
import kotlin.random.Random

/**
 * Lanefall's board in the falling-piano-tile style: ink-black tiles that fill
 * their lane, on a bright backdrop that drifts through three colour moods as
 * the song plays and breathes with the beat.
 *
 * Effects: a shockwave and sparks on every hit, a light beam up the lane, a
 * gold trail behind a finger dragging a slide, score pop-ups for slide and
 * hold bonuses, a banner every 25 combo, a gold "fever" glow from 50 combo,
 * confetti when a song is cleared, and a shake and red vignette on a mistake.
 *
 * Nothing is allocated per frame: particles, rings and pop-ups live in
 * fixed pools, and the numbers on screen are cached as strings.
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

    // ---------------------------------------------------------------- colours (original palette)

    private val moods = arrayOf(
        intArrayOf(Color.rgb(30, 34, 104), Color.rgb(92, 52, 160), Color.rgb(206, 92, 168)),
        intArrayOf(Color.rgb(12, 60, 118), Color.rgb(36, 124, 178), Color.rgb(104, 206, 214)),
        intArrayOf(Color.rgb(64, 22, 88), Color.rgb(158, 52, 116), Color.rgb(246, 146, 98)),
    )
    private val tileTop = Color.rgb(38, 41, 66)
    private val tileBottom = Color.rgb(7, 8, 14)
    private val tileEdge = Color.rgb(86, 92, 138)
    private val startTop = Color.rgb(108, 243, 255)
    private val startBottom = Color.rgb(54, 120, 255)
    private val holdBlue = Color.rgb(140, 216, 255)
    private val cyan = Color.rgb(108, 243, 255)
    private val gold = Color.rgb(255, 214, 96)
    private val pink = Color.rgb(255, 95, 210)
    private val red = Color.rgb(255, 58, 78)
    private val confetti = intArrayOf(gold, cyan, pink, Color.WHITE, Color.rgb(124, 242, 166))

    // ---------------------------------------------------------------- paints

    private val moodPaints = Array(moods.size) { Paint() }
    private val lanePaint = Paint()
    private val hitBand = Paint()
    private val pressPaint = Paint()
    private val holdGlow = Paint(Paint.ANTI_ALIAS_FLAG)
    private val beamPaints = Array(3) { Paint() }
    private val tileShader = LinearGradient(0f, 0f, 0f, 1f, tileTop, tileBottom, Shader.TileMode.CLAMP)
    private val startShader = LinearGradient(0f, 0f, 0f, 1f, startTop, startBottom, Shader.TileMode.CLAMP)
    private val tilePaint = Paint(Paint.ANTI_ALIAS_FLAG).apply { shader = tileShader }
    private val startPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply { shader = startShader }
    private val shaderMatrix = Matrix()
    private val progressPaint = Paint()
    private val vignette = Paint()
    private val fingerGlow = Paint(Paint.ANTI_ALIAS_FLAG)
    private val fingerGold = Paint(Paint.ANTI_ALIAS_FLAG)
    private val fill = Paint(Paint.ANTI_ALIAS_FLAG)
    private val stroke = Paint(Paint.ANTI_ALIAS_FLAG).apply { style = Paint.Style.STROKE }
    private val line = Paint(Paint.ANTI_ALIAS_FLAG).apply { style = Paint.Style.STROKE; strokeCap = Paint.Cap.ROUND }
    private val heavy: Typeface? = Typeface.create("sans-serif-black", Typeface.NORMAL)
    private val medium: Typeface? = Typeface.create("sans-serif-medium", Typeface.NORMAL)
    private val big = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        color = Color.WHITE
        textAlign = Paint.Align.CENTER
        typeface = heavy
    }
    private val label = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        color = Color.WHITE
        textAlign = Paint.Align.CENTER
        typeface = medium
        letterSpacing = 0.14f
    }
    private val rect = RectF()
    private val path = Path()
    private val starPath = Path()
    private val rng = Random(3)

    // ---------------------------------------------------------------- backdrop

    private val sparkX = FloatArray(50)
    private val sparkY = FloatArray(50)
    private val sparkS = FloatArray(50)
    private val orbX = FloatArray(12)
    private val orbY = FloatArray(12)
    private val orbR = FloatArray(12)
    private val orbA = IntArray(12)

    // ---------------------------------------------------------------- particles

    private val pMax = 420
    private val px = FloatArray(pMax); private val py = FloatArray(pMax)
    private val pvx = FloatArray(pMax); private val pvy = FloatArray(pMax)
    private val plife = FloatArray(pMax); private val pmax = FloatArray(pMax)
    private val psize = FloatArray(pMax); private val pgrav = FloatArray(pMax)
    private val pcol = IntArray(pMax); private val pkind = IntArray(pMax)
    private var pNext = 0

    // Shockwave rings.
    private val rMax = 28
    private val rx = FloatArray(rMax); private val ry = FloatArray(rMax)
    private val rage = FloatArray(rMax) { 9f }; private val rlife = FloatArray(rMax)
    private val rradius = FloatArray(rMax); private val rwidth = FloatArray(rMax)
    private val rcol = IntArray(rMax)
    private var rNext = 0

    // Score pop-ups.
    private val uMax = 12
    private val utext = arrayOfNulls<String>(uMax)
    private val ux = FloatArray(uMax); private val uy = FloatArray(uMax)
    private val uage = FloatArray(uMax) { 9f }; private val ucol = IntArray(uMax)
    private val usize = FloatArray(uMax)
    private var uNext = 0
    private val plusText = Array(41) { "+$it" }

    // Lane beams after a hit.
    private val laneFlash = FloatArray(LANES)
    private val laneFlashKind = IntArray(LANES)

    // ---------------------------------------------------------------- HUD state

    private var lastJudge: Judgement? = null
    private var judgeAge = 10f
    private var starFlash = 10f
    private var roundFlash = 10f
    private var comboPop = 10f
    private var comboShown = -1
    private var comboText = ""
    private var bannerAge = 10f
    private var bannerText = ""
    private var shownScore = 0.0
    private var scoreShownInt = -1
    private var scoreText = "0"
    private var roundShown = -1
    private var roundText = ""
    private var fpsShown = -1
    private var fpsText = ""
    private var shake = 0f
    private var failAge = 10f
    private var fever = 0f
    private var holdSparkTimer = 0
    private var beatLen = 0.0
    private var beatPhase = 0.0

    /** Per note: start time of the next note in the same lane (caps tile height). */
    private var nextInLane = DoubleArray(0)

    fun setSize(w: Int, h: Int) {
        width = max(1, w); height = max(1, h)
        val wf = width.toFloat()
        val hf = height.toFloat()
        for (i in moods.indices) {
            moodPaints[i].shader = LinearGradient(0f, 0f, 0f, hf, moods[i], floatArrayOf(0f, 0.55f, 1f), Shader.TileMode.CLAMP)
        }
        val hy = hitY
        hitBand.shader = LinearGradient(0f, hy - 34 * density, 0f, hy, Color.argb(0, 255, 255, 255), Color.argb(56, 255, 255, 255), Shader.TileMode.CLAMP)
        pressPaint.shader = LinearGradient(0f, hy, 0f, hy - hf * 0.5f, Color.argb(80, 255, 255, 255), Color.argb(0, 255, 255, 255), Shader.TileMode.CLAMP)
        holdGlow.shader = LinearGradient(0f, hy, 0f, hy - tileH * 1.1f, Color.argb(235, 140, 216, 255), Color.argb(0, 140, 216, 255), Shader.TileMode.CLAMP)
        val beamColors = intArrayOf(gold, cyan, Color.WHITE)
        for (k in beamPaints.indices) {
            val c = beamColors[k]
            beamPaints[k].shader = LinearGradient(
                0f, hy, 0f, hy - hf * 0.62f,
                Color.argb(150, Color.red(c), Color.green(c), Color.blue(c)), Color.argb(0, Color.red(c), Color.green(c), Color.blue(c)),
                Shader.TileMode.CLAMP,
            )
        }
        progressPaint.shader = LinearGradient(0f, 0f, wf, 0f, gold, pink, Shader.TileMode.CLAMP)
        vignette.shader = RadialGradient(
            wf / 2, hf / 2, max(wf, hf) * 0.72f,
            intArrayOf(Color.argb(0, 255, 40, 60), Color.argb(0, 255, 40, 60), Color.argb(170, 255, 40, 60)),
            floatArrayOf(0f, 0.5f, 1f), Shader.TileMode.CLAMP,
        )
        val fr = laneW * 0.55f
        fingerGlow.shader = RadialGradient(0f, 0f, fr, Color.argb(110, 255, 255, 255), Color.argb(0, 255, 255, 255), Shader.TileMode.CLAMP)
        fingerGold.shader = RadialGradient(0f, 0f, fr, Color.argb(200, 255, 214, 96), Color.argb(0, 255, 214, 96), Shader.TileMode.CLAMP)
        lanePaint.strokeWidth = max(1f, density)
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
        // Where the beats fall: the circular mean of tile times around the beat.
        beatLen = if (engine.chart.bpm > 0) engine.chart.beat else 0.0
        if (beatLen > 0 && notes.isNotEmpty()) {
            var sx = 0.0
            var sy = 0.0
            for (n in notes) {
                val a = 2 * PI * (n.t / beatLen)
                sx += cos(a); sy += sin(a)
            }
            beatPhase = atan2(sy, sx) / (2 * PI) * beatLen
        }
        shownScore = 0.0
        comboShown = -1
        failAge = 10f
        shake = 0f
    }

    /** Pixels per second of song time at the current speed. */
    fun pps(engine: GameEngine) = hitY / engine.travelTime.toFloat()

    /** 1 on each beat, falling quickly to 0 before the next. */
    private fun beatPulse(t: Double): Float {
        if (beatLen <= 0) return 0f
        val f = (t - beatPhase) / beatLen
        val frac = (f - floor(f)).toFloat()
        val p = 1f - frac
        return p * p * p * p
    }

    fun draw(
        c: Canvas, e: GameEngine, disp: Double, clock: Double, dt: Float,
        pressed: BooleanArray, fps: Float, showFps: Boolean, fingers: Fingers? = null,
    ) {
        val w = width.toFloat()
        val h = height.toFloat()
        val lw = laneW
        val hy = hitY
        val pps = pps(e)
        val prog = e.progressAt(e.displayTime(clock)).toFloat().coerceIn(0f, 1f)
        val playing = e.state == EngineState.PLAYING
        val beat = if (playing) beatPulse(disp) else 0f
        fever += ((if (playing && e.combo >= 50) 1f else 0f) - fever) * min(1f, dt * 3f)

        // A mistake shakes the board.
        shake = max(0f, shake - dt)
        c.save()
        if (shake > 0f) {
            val amp = 9 * density * (shake / 0.4f)
            c.translate((rng.nextFloat() - 0.5f) * 2 * amp, (rng.nextFloat() - 0.5f) * 2 * amp)
        }

        drawBackdrop(c, e, prog, dt, pps, beat)
        lanePaint.color = blend(Color.WHITE, gold, fever)
        lanePaint.alpha = (60 + 40 * beat + 60 * fever).toInt()
        for (l in 1 until LANES) c.drawLine(l * lw, 0f, l * lw, h, lanePaint)
        for (l in 0 until LANES) {
            if (pressed[l]) c.drawRect(l * lw, hy - h * 0.5f, (l + 1) * lw, h, pressPaint)
            if (laneFlash[l] > 0f) {
                val p = beamPaints[laneFlashKind[l]]
                p.alpha = (255 * laneFlash[l]).toInt()
                c.drawRect(l * lw, hy - h * 0.62f, (l + 1) * lw, hy, p)
                laneFlash[l] = max(0f, laneFlash[l] - dt * 3.2f)
            }
        }
        hitBand.alpha = (170 + 85 * beat).toInt()
        c.drawRect(0f, hy - 34 * density, w, hy, hitBand)
        fill.color = blend(Color.WHITE, gold, fever)
        fill.alpha = (120 + 110 * beat).toInt().coerceAtMost(255)
        c.drawRect(0f, hy - density * (1 + beat), w, hy + density * (1 + beat), fill)

        // Tiles.
        val notes = e.notes
        val topTime = disp + hy / pps + 0.2
        val bottomTime = disp - (h - hy) / pps - 0.4
        val pad = max(1f, density * 1.5f)
        val first = lowerBound(notes, bottomTime - 8.0)
        for (i in first until notes.size) {
            val n = notes[i]
            if (n.t > topTime) break
            val nx = n.slideNext ?: continue
            drawRibbon(c, n, nx, disp, pps, lw)
        }
        for (i in first until notes.size) {
            val n = notes[i]
            if (n.t > topTime) break
            if (n.end < bottomTime) continue
            drawNote(c, e, n, disp, clock, pps, lw, pad, beat)
        }

        if (e.state == EngineState.READY) drawStartTile(c, e, clock, lw, pad)

        // Mistake marker: a red tile where an empty lane was tapped.
        if (e.state == EngineState.FAILED) {
            val flash = 0.5f + 0.5f * sin(clock * 14).toFloat()
            if (e.failNote == null && e.failLane >= 0) {
                val y = (hy - (e.failTouchTime - disp) * pps).toFloat()
                rect.set(e.failLane * lw + pad, y - tileH * 0.5f, (e.failLane + 1) * lw - pad, y + tileH * 0.5f)
                fill.color = red
                fill.alpha = (150 + 105 * flash).toInt()
                c.drawRoundRect(rect, 6 * density, 6 * density, fill)
            }
            fill.color = red; fill.alpha = 30
            c.drawRect(0f, 0f, w, h, fill)
        }

        consumeFx(e, disp, pps, lw)
        drawRings(c, dt)
        drawParticles(c, dt)
        if (fingers != null) drawFingers(c, fingers, dt)
        drawPopups(c, dt)
        c.restore()

        // A red vignette pulses after a mistake.
        failAge += dt
        if (e.state == EngineState.FAILED) {
            vignette.alpha = (255 * (0.6f + 0.4f * sin(failAge * 6f))).toInt().coerceIn(0, 255)
            c.drawRect(0f, 0f, w, h, vignette)
        }
        drawHud(c, e, clock, dt, fps, showFps, prog)
    }

    // ---------------------------------------------------------------- backdrop

    private fun drawBackdrop(c: Canvas, e: GameEngine, prog: Float, dt: Float, pps: Float, beat: Float) {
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
        // The whole board breathes a little on each beat.
        if (beat > 0.01f) {
            fill.color = Color.WHITE
            fill.alpha = (14 * beat).toInt()
            c.drawRect(0f, 0f, w, h, fill)
        }
        // Soft light circles rise slowly; sparkles fall with the tiles.
        fill.color = Color.WHITE
        for (i in orbX.indices) {
            orbY[i] -= dt * 10 * density
            if (orbY[i] < -orbR[i]) { orbY[i] = h + orbR[i]; orbX[i] = rng.nextFloat() * w }
            fill.alpha = orbA[i] + (8 * beat).toInt()
            c.drawCircle(orbX[i], orbY[i], orbR[i] * (1 + 0.04f * beat), fill)
        }
        val drift = if (e.state == EngineState.PLAYING) dt * pps * 0.08f else dt * 6 * density
        for (i in sparkX.indices) {
            sparkY[i] += drift * (sparkS[i] / density)
            if (sparkY[i] > h) { sparkY[i] -= h; sparkX[i] = rng.nextFloat() * w }
            fill.color = if (fever > 0.05f && i % 3 == 0) gold else Color.WHITE
            fill.alpha = (70 + 50 * sparkS[i] / density + 60 * fever).toInt().coerceAtMost(230)
            c.drawCircle(sparkX[i], sparkY[i], sparkS[i], fill)
        }
    }

    // ---------------------------------------------------------------- tiles

    /** An ink-black tile with a soft shadow, a lit top edge and a bright strike edge at the bottom. */
    private fun inkTile(c: Canvas, failed: Boolean) {
        val r = 6 * density
        fill.color = Color.BLACK
        fill.alpha = 60
        c.drawRoundRect(rect.left, rect.top + 3 * density, rect.right, rect.bottom + 3 * density, r, r, fill)
        if (failed) {
            fill.color = red
            fill.alpha = 250
            c.drawRoundRect(rect, r, r, fill)
            return
        }
        shaderMatrix.setScale(1f, max(1f, rect.height()))
        shaderMatrix.postTranslate(0f, rect.top)
        tileShader.setLocalMatrix(shaderMatrix)
        c.drawRoundRect(rect, r, r, tilePaint)
        fill.color = tileEdge
        fill.alpha = 210
        c.drawRect(rect.left + r, rect.top + density, rect.right - r, rect.top + 2.6f * density, fill)
        fill.color = Color.WHITE
        fill.alpha = 70
        c.drawRect(rect.left + r, rect.bottom - 3.2f * density, rect.right - r, rect.bottom - 1.6f * density, fill)
    }

    /** A tapped tile: a quick white (or gold) flash that swells slightly, then pale glass that keeps falling. */
    private fun pressedTile(c: Canvas, age: Float, color: Int) {
        val r = 6 * density
        if (age < 0.14f) {
            val swell = (1f - age / 0.14f) * 4 * density
            rect.inset(-swell, -swell)
            fill.color = color
            fill.alpha = (240 - 1100 * age).toInt().coerceIn(80, 240)
            c.drawRoundRect(rect, r, r, fill)
            rect.inset(swell, swell)
        } else {
            fill.color = color
            fill.alpha = 40
            c.drawRoundRect(rect, r, r, fill)
            stroke.color = color
            stroke.alpha = 80
            stroke.strokeWidth = 1.5f * density
            c.drawRoundRect(rect, r, r, stroke)
        }
    }

    private fun drawRibbon(c: Canvas, n: GameNote, nx: GameNote, disp: Double, pps: Float, lw: Float) {
        val hy = hitY
        val x1 = (n.lane + 0.5f) * lw
        val x2 = (nx.lane + 0.5f) * lw
        val y1 = (hy - (n.t - disp) * pps).toFloat() - tileH * 0.5f
        val y2 = (hy - (nx.t - disp) * pps).toFloat() - tileH * 0.5f
        val done = n.state == GameNote.HIT && nx.state == GameNote.HIT
        line.color = Color.WHITE
        line.alpha = if (done) 26 else 70
        line.strokeWidth = lw * 0.22f
        c.drawLine(x1, y1, x2, y2, line)
        if (done && nx.dragged) {
            line.color = gold
            line.alpha = 220
            line.strokeWidth = lw * 0.07f
        } else {
            line.color = Color.WHITE
            line.alpha = if (done) 60 else 170
            line.strokeWidth = lw * 0.045f
        }
        c.drawLine(x1, y1, x2, y2, line)
    }

    private fun drawNote(c: Canvas, e: GameEngine, n: GameNote, disp: Double, clock: Double, pps: Float, lw: Float, pad: Float, beat: Float) {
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
                    if (rect.height() > 0) pressedTile(c, 1f, if (n.holdComplete) gold else Color.WHITE)
                    return
                }
                if (bottom - top < tileH * 0.6f) top = bottom - tileH * 0.6f
                rect.set(left, top, right, bottom)
                inkTile(c, failedHere)
                // The string the note follows, and the ring you press.
                val ringY = if (holding) hy - lw * 0.17f else bottom - tileH * 0.3f
                fill.color = holdBlue
                fill.alpha = if (holding) 255 else 180
                val sw = (if (holding) 4f else 3f) * density
                if (ringY - (top + 10 * density) > 0) c.drawRect(cx - sw / 2, top + 10 * density, cx + sw / 2, ringY, fill)
                if (holding) {
                    rect.set(left, max(top, hy - tileH * 1.1f), right, hy)
                    c.drawRoundRect(rect, 6 * density, 6 * density, holdGlow)
                    fill.color = Color.WHITE
                    fill.alpha = 255
                    c.drawCircle(cx, ringY, lw * (0.11f + 0.02f * beat), fill)
                    stroke.color = holdBlue
                    stroke.alpha = 200
                    stroke.strokeWidth = 2 * density
                    c.drawCircle(cx, ringY, lw * (0.16f + 0.04f * beat), stroke)
                    holdSparkTimer++
                    if (holdSparkTimer % 3 == 0) emit(cx, hy, 2, holdBlue, 0.6f, DOT)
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
                    pressedTile(c, (disp - n.hitAt).toFloat(), if (n.dragged) gold else Color.WHITE)
                    return
                }
                inkTile(c, failedHere)
                if (n.type == NoteType.SLIDE) {
                    val nx = n.slideNext
                    val pv = n.slidePrev
                    val dir = when {
                        nx != null -> nx.lane - n.lane
                        pv != null -> n.lane - pv.lane
                        else -> 0
                    }
                    drawChevron(c, rect.centerX(), rect.centerY(), lw * 0.15f, dir, gold)
                }
            }
        }
    }

    private fun drawStartTile(c: Canvas, e: GameEngine, clock: Double, lw: Float, pad: Float) {
        val hy = hitY
        val h = height.toFloat()
        val l = e.startLane
        rect.set(l * lw + pad, hy - tileH, (l + 1) * lw - pad, hy)
        val r = 6 * density
        val pulse = 0.5f + 0.5f * sin(clock * 5).toFloat()
        // Rings breathe out from the tile.
        val k = ((clock * 0.9) - floor(clock * 0.9)).toFloat()
        stroke.color = Color.WHITE
        stroke.alpha = (160 * (1 - k)).toInt()
        stroke.strokeWidth = 2 * density
        val g = k * 14 * density
        rect.inset(-g, -g)
        c.drawRoundRect(rect, r + g, r + g, stroke)
        rect.inset(g, g)
        shaderMatrix.setScale(1f, rect.height())
        shaderMatrix.postTranslate(0f, rect.top)
        startShader.setLocalMatrix(shaderMatrix)
        startPaint.alpha = (215 + 40 * pulse).toInt()
        c.drawRoundRect(rect, r, r, startPaint)
        stroke.alpha = (140 + 115 * pulse).toInt()
        stroke.strokeWidth = 2.5f * density
        c.drawRoundRect(rect, r, r, stroke)
        stroke.alpha = 255
        label.textSize = h * 0.024f
        label.color = Color.WHITE
        label.alpha = 255
        c.drawText("START", rect.centerX(), rect.centerY() + label.textSize * 0.35f, label)
        label.textSize = h * 0.019f
        label.alpha = 230
        label.setShadowLayer(6 * density, 0f, 0f, Color.argb(140, 0, 0, 0))
        c.drawText("TAP THE BLUE TILE TO BEGIN", width / 2f, hy + h * 0.08f, label)
        label.clearShadowLayer()
    }

    private fun drawChevron(c: Canvas, cx: Float, cy: Float, s: Float, dir: Int, color: Int) {
        line.color = color
        line.alpha = 245
        line.strokeWidth = 4 * density
        line.strokeJoin = Paint.Join.ROUND
        path.reset()
        if (dir >= 0) {
            path.moveTo(cx - s * 0.5f, cy - s); path.lineTo(cx + s * 0.5f, cy); path.lineTo(cx - s * 0.5f, cy + s)
        } else {
            path.moveTo(cx + s * 0.5f, cy - s); path.lineTo(cx - s * 0.5f, cy); path.lineTo(cx + s * 0.5f, cy + s)
        }
        c.drawPath(path, line)
    }

    // ---------------------------------------------------------------- effects

    private fun consumeFx(e: GameEngine, disp: Double, pps: Float, lw: Float) {
        val fx = e.fx
        if (fx.isEmpty()) return
        val hy = hitY
        for (k in 0 until fx.size) {
            val f = fx[k]
            val lx = (f.lane + 0.5f) * lw
            when (f.kind) {
                FxEvent.HIT -> {
                    val n = f.note
                    val y = if (n != null) min(hy, (hy - (n.t - disp) * pps).toFloat()) - tileH * 0.45f else hy
                    val color = when {
                        n?.dragged == true -> gold
                        n?.type == NoteType.HOLD -> holdBlue
                        f.judgement == Judgement.PERFECT -> gold
                        f.judgement == Judgement.GREAT -> cyan
                        else -> Color.WHITE
                    }
                    val perfect = f.judgement == Judgement.PERFECT
                    emit(lx, y, if (perfect) 14 else 9, color, 1f, SPARK)
                    emit(lx, y, 5, Color.WHITE, 0.6f, DOT)
                    ring(lx, y, color, lw * (if (perfect) 0.85f else 0.65f), 0.32f, 5 * density)
                    if (f.lane in 0 until LANES) {
                        laneFlash[f.lane] = 1f
                        laneFlashKind[f.lane] = when {
                            n?.dragged == true || perfect -> 0
                            f.judgement == Judgement.GREAT -> 1
                            else -> 2
                        }
                    }
                    if (f.value > 0) popup(plusText[f.value.coerceIn(0, 40)], lx, y - tileH * 0.15f, gold, 0.026f)
                    lastJudge = f.judgement
                    judgeAge = 0f
                }
                FxEvent.SLIDE_DONE -> {
                    val y = hy - tileH * 0.6f
                    emit(lx, y, 26, gold, 1.4f, SPARK)
                    ring(lx, y, gold, lw * 1.4f, 0.45f, 7 * density)
                    popup("SLIDE ${plusText[f.value.coerceIn(0, 40)]}", lx.coerceIn(lw * 0.9f, width - lw * 0.9f), y - tileH * 0.35f, gold, 0.032f)
                }
                FxEvent.HOLD_TICK -> ring(lx, hy - lw * 0.17f, holdBlue, lw * 0.45f, 0.3f, 3 * density)
                FxEvent.HOLD_DONE -> {
                    emit(lx, hy, 18, gold, 1.2f, SPARK)
                    ring(lx, hy - tileH * 0.3f, gold, lw, 0.4f, 6 * density)
                    popup(plusText[Timing.HOLD_COMPLETE_BONUS], lx, hy - tileH * 0.7f, gold, 0.026f)
                }
                FxEvent.COMBO -> {
                    bannerAge = 0f
                    bannerText = f.value.toString()
                    for (l in 0 until LANES) {
                        emit((l + 0.5f) * lw, hy, 10, if (l % 2 == 0) gold else pink, 1.3f, SPARK)
                        laneFlash[l] = 1f
                        laneFlashKind[l] = 0
                    }
                    ring(width / 2f, height * 0.24f, gold, width * 0.6f, 0.6f, 8 * density)
                }
                FxEvent.STAR -> {
                    starFlash = 0f
                    val sx = starX(e.stars - 1)
                    emit(sx, starY(), 16, gold, 0.8f, SPARK)
                    ring(sx, starY(), gold, 34 * density, 0.5f, 4 * density)
                }
                FxEvent.ROUND -> {
                    roundFlash = 0f
                    for (i in 0 until 70) {
                        val x = rng.nextFloat() * width
                        emit(x, height + 10 * density, 1, confetti[i % confetti.size], 2.2f, CONFETTI)
                    }
                }
                FxEvent.FAIL_MISS, FxEvent.FAIL_TAP -> {
                    emit(lx, hy, 22, red, 1.3f, SPARK)
                    ring(lx, hy - tileH * 0.4f, red, lw * 1.2f, 0.5f, 7 * density)
                    shake = 0.4f
                    failAge = 0f
                }
                FxEvent.SLIDE_MISS -> ring(lx, hy - tileH * 0.4f, Color.WHITE, lw * 0.5f, 0.3f, 3 * density)
            }
        }
        fx.clear()
    }

    private fun emit(x: Float, y: Float, count: Int, color: Int, power: Float, kind: Int) {
        for (k in 0 until count) {
            val i = pNext
            pNext = (pNext + 1) % pMax
            px[i] = x; py[i] = y
            pcol[i] = color
            pkind[i] = kind
            when (kind) {
                CONFETTI -> {
                    pvx[i] = (rng.nextFloat() - 0.5f) * 260 * density
                    pvy[i] = -(700 + rng.nextFloat() * 700) * density
                    pgrav[i] = 520 * density
                    pmax[i] = 1.6f + rng.nextFloat() * 0.8f
                    psize[i] = (3 + rng.nextFloat() * 3) * density
                }
                else -> {
                    val a = rng.nextFloat() * 2 * PI.toFloat()
                    val sp = (140 + rng.nextFloat() * 380) * density * power
                    pvx[i] = cos(a) * sp
                    pvy[i] = sin(a) * sp - 200 * density * power
                    pgrav[i] = if (kind == SPARK) 1100 * density else 500 * density
                    pmax[i] = if (kind == SPARK) 0.3f + rng.nextFloat() * 0.25f else 0.45f + rng.nextFloat() * 0.35f
                    psize[i] = if (kind == SPARK) 2.4f * density else (1.4f + rng.nextFloat() * 1.8f) * density
                }
            }
            plife[i] = pmax[i]
        }
    }

    private fun drawParticles(c: Canvas, dt: Float) {
        for (i in 0 until pMax) {
            if (plife[i] <= 0f) continue
            plife[i] -= dt
            px[i] += pvx[i] * dt
            py[i] += pvy[i] * dt
            pvy[i] += pgrav[i] * dt
            pvx[i] *= 1f - min(0.9f, dt * 1.5f)
            val k = (plife[i] / pmax[i]).coerceIn(0f, 1f)
            when (pkind[i]) {
                SPARK -> {
                    line.color = pcol[i]
                    line.alpha = (255 * k).toInt()
                    line.strokeWidth = psize[i] * (0.5f + 0.5f * k)
                    c.drawLine(px[i], py[i], px[i] - pvx[i] * 0.028f, py[i] - pvy[i] * 0.028f, line)
                }
                CONFETTI -> {
                    fill.color = pcol[i]
                    fill.alpha = (255 * min(1f, k * 2)).toInt()
                    val s = psize[i]
                    val flip = 0.25f + 0.75f * kotlin.math.abs(sin(plife[i] * 9f + i))
                    c.drawRect(px[i] - s, py[i] - s * flip, px[i] + s, py[i] + s * flip, fill)
                }
                else -> {
                    fill.color = pcol[i]
                    fill.alpha = (230 * k).toInt()
                    c.drawCircle(px[i], py[i], psize[i] * (0.4f + 0.6f * k), fill)
                }
            }
        }
    }

    private fun ring(x: Float, y: Float, color: Int, radius: Float, life: Float, width: Float) {
        val i = rNext
        rNext = (rNext + 1) % rMax
        rx[i] = x; ry[i] = y; rcol[i] = color; rradius[i] = radius; rlife[i] = life; rwidth[i] = width
        rage[i] = 0f
    }

    private fun drawRings(c: Canvas, dt: Float) {
        for (i in 0 until rMax) {
            if (rage[i] >= rlife[i]) continue
            rage[i] += dt
            val k = (rage[i] / rlife[i]).coerceIn(0f, 1f)
            val inv = 1 - k
            stroke.color = rcol[i]
            stroke.alpha = (230 * inv).toInt()
            stroke.strokeWidth = rwidth[i] * inv + density * 0.8f
            c.drawCircle(rx[i], ry[i], rradius[i] * (1 - inv * inv * inv), stroke)
        }
    }

    private fun popup(text: String, x: Float, y: Float, color: Int, size: Float) {
        val i = uNext
        uNext = (uNext + 1) % uMax
        utext[i] = text; ux[i] = x; uy[i] = y; ucol[i] = color; usize[i] = size; uage[i] = 0f
    }

    private fun drawPopups(c: Canvas, dt: Float) {
        val h = height.toFloat()
        for (i in 0 until uMax) {
            val t = utext[i] ?: continue
            if (uage[i] > 0.8f) continue
            uage[i] += dt
            val k = (uage[i] / 0.8f).coerceIn(0f, 1f)
            val pop = if (uage[i] < 0.1f) 0.7f + 3f * uage[i] else 1f
            big.textSize = h * usize[i] * pop
            big.color = ucol[i]
            big.alpha = (255 * (1 - k * k)).toInt()
            big.setShadowLayer(6 * density, 0f, 2 * density, Color.argb(150, 0, 0, 0))
            c.drawText(t, ux[i], uy[i] - k * 46 * density, big)
            big.clearShadowLayer()
        }
    }

    private fun drawFingers(c: Canvas, f: Fingers, dt: Float) {
        f.tick(dt)
        for (i in 0 until Fingers.MAX) {
            if (!f.on[i]) continue
            if (f.sliding[i]) {
                // A gold comet trail behind a finger dragging a slide.
                val n = f.trailN[i]
                val tx = f.trailX[i]; val ty = f.trailY[i]
                for (k in 1 until n) {
                    val a = k / n.toFloat()
                    line.color = gold
                    line.alpha = (220 * a).toInt()
                    line.strokeWidth = laneW * 0.16f * a
                    c.drawLine(tx[k - 1], ty[k - 1], tx[k], ty[k], line)
                }
                c.save()
                c.translate(f.x[i], f.y[i])
                c.drawCircle(0f, 0f, laneW * 0.55f, fingerGold)
                c.restore()
                if (rng.nextInt(3) == 0) emit(f.x[i], f.y[i], 1, gold, 0.35f, DOT)
            } else {
                c.save()
                c.translate(f.x[i], f.y[i])
                c.drawCircle(0f, 0f, laneW * 0.55f, fingerGlow)
                c.restore()
            }
            // A ripple where the finger landed.
            val a = f.age[i]
            if (a < 0.3f) {
                stroke.color = Color.WHITE
                stroke.alpha = (180 * (1 - a / 0.3f)).toInt()
                stroke.strokeWidth = 2 * density
                c.drawCircle(f.x[i], f.y[i], laneW * (0.2f + a * 1.2f), stroke)
            }
        }
    }

    // ---------------------------------------------------------------- HUD

    private fun starX(i: Int): Float {
        val sr = 9 * density
        val w = width.toFloat()
        return (w * (i.coerceIn(0, 2) + 1) / 3f).coerceIn(sr + 6 * density, w - sr - 6 * density)
    }

    private fun starY(): Float = 4 * density + 9 * density * 0.6f

    private fun drawHud(c: Canvas, e: GameEngine, clock: Double, dt: Float, fps: Float, showFps: Boolean, prog: Float) {
        val w = width.toFloat()
        val h = height.toFloat()

        // Progress bar along the top, with the three stars sitting on it.
        val barH = 4 * density
        fill.color = Color.WHITE
        fill.alpha = 50
        c.drawRect(0f, 0f, w, barH, fill)
        c.drawRect(0f, 0f, w * prog, barH, progressPaint)
        val sr = 9 * density
        starFlash += dt
        val flash = if (starFlash < 0.6f) 1f + 0.7f * (1 - starFlash / 0.6f) else 1f
        for (i in 0 until 3) {
            val sx = starX(i)
            val sy = starY()
            val on = i < e.stars
            fill.color = Color.BLACK
            fill.alpha = 100
            drawStar(c, sx, sy + density, sr * 1.12f)
            fill.color = if (on) gold else Color.WHITE
            fill.alpha = if (on) 255 else 140
            drawStar(c, sx, sy, if (on && i == e.stars - 1) sr * flash else sr)
        }

        // Score, counting up smoothly.
        shownScore += (e.score - shownScore) * min(1.0, dt * 14.0)
        if (e.score - shownScore < 0.5) shownScore = e.score.toDouble()
        val si = shownScore.toInt()
        if (si != scoreShownInt) { scoreShownInt = si; scoreText = si.toString() }
        big.textSize = h * 0.058f
        big.color = Color.WHITE
        big.alpha = 255
        big.setShadowLayer(10 * density, 0f, 2 * density, Color.argb(130, 0, 0, 0))
        c.drawText(scoreText, w / 2, h * 0.1f, big)
        big.clearShadowLayer()

        // Crowns in endless rounds.
        if (e.crowns > 0 || e.round > 1) {
            val cy = h * 0.13f
            val cr = 10 * density
            for (i in 0 until 3) {
                fill.color = if (i < e.crowns) gold else Color.WHITE
                fill.alpha = if (i < e.crowns) 255 else 110
                drawCrown(c, w / 2 + (i - 1) * cr * 2.8f, cy, cr)
            }
            if (e.round != roundShown) { roundShown = e.round; roundText = "ROUND ${e.round}" }
            label.textSize = h * 0.016f
            label.color = Color.WHITE
            label.alpha = 220
            c.drawText(roundText, w / 2, cy + cr * 2.6f, label)
        }

        // Judgement and combo.
        judgeAge += dt
        val judgeY = hitY - h * 0.28f
        if (lastJudge != null && judgeAge < 0.55f) {
            val j = lastJudge!!
            val a = (1 - judgeAge / 0.55f).coerceIn(0f, 1f)
            val scale = 1f + 0.35f * (1 - min(1f, judgeAge / 0.1f))
            val col = when (j) {
                Judgement.PERFECT -> gold
                Judgement.GREAT -> cyan
                Judgement.GOOD -> Color.WHITE
            }
            label.textSize = h * 0.032f * scale
            label.color = col
            label.alpha = (255 * a).toInt()
            label.setShadowLayer(12 * density, 0f, 0f, Color.argb((170 * a).toInt(), Color.red(col), Color.green(col), Color.blue(col)))
            c.drawText(j.label, w / 2, judgeY, label)
            label.clearShadowLayer()
        }
        if (e.combo != comboShown) {
            if (e.combo > comboShown) comboPop = 0f
            comboShown = e.combo
            comboText = e.combo.toString()
        }
        comboPop += dt
        if (e.combo >= 3) {
            val pop = 1f + 0.22f * (1 - min(1f, comboPop / 0.12f))
            val col = blend(Color.WHITE, gold, fever)
            big.textSize = h * 0.042f * pop
            big.color = col
            big.alpha = 235
            big.setShadowLayer(8 * density, 0f, 2 * density, Color.argb(120, 0, 0, 0))
            c.drawText(comboText, w / 2, judgeY + h * 0.052f, big)
            big.clearShadowLayer()
            label.textSize = h * 0.014f
            label.color = col
            label.alpha = 200
            c.drawText("COMBO", w / 2, judgeY + h * 0.072f, label)
        }

        // Combo milestone banner.
        bannerAge += dt
        if (bannerAge < 1.3f) {
            val k = bannerAge / 1.3f
            val a = if (k < 0.75f) 1f else (1 - (k - 0.75f) / 0.25f)
            val s = if (bannerAge < 0.15f) 0.6f + 0.4f * (bannerAge / 0.15f) * 1.15f else 1.06f - 0.06f * min(1f, (bannerAge - 0.15f) / 0.2f)
            big.textSize = h * 0.11f * s
            big.color = gold
            big.alpha = (255 * a).toInt()
            big.setShadowLayer(18 * density, 0f, 0f, Color.argb((200 * a).toInt(), 255, 150, 60))
            // Above the judgement and combo counter (judgeY is about 0.52 h), so the three never overlap.
            c.drawText(bannerText, w / 2, h * 0.27f, big)
            big.clearShadowLayer()
            label.textSize = h * 0.026f
            label.color = Color.WHITE
            label.alpha = (255 * a).toInt()
            c.drawText("COMBO!", w / 2, h * 0.27f + h * 0.04f, label)
        }

        // Countdown with a ring that empties each second.
        val cd = e.countdownLeft(clock)
        if (cd > 0.0) {
            val n = ceil(cd).toInt()
            val frac = (cd - floor(cd)).toFloat()
            val cy = h * 0.42f
            val rr = h * 0.085f
            stroke.color = Color.WHITE
            stroke.alpha = 60
            stroke.strokeWidth = 5 * density
            c.drawCircle(w / 2, cy, rr, stroke)
            stroke.color = gold
            stroke.alpha = 255
            stroke.strokeCap = Paint.Cap.ROUND
            rect.set(w / 2 - rr, cy - rr, w / 2 + rr, cy + rr)
            c.drawArc(rect, -90f, 360f * frac, false, stroke)
            stroke.strokeCap = Paint.Cap.BUTT
            if (n in 1..9) {
                big.textSize = h * 0.1f * (0.85f + 0.3f * frac)
                big.color = Color.WHITE
                big.alpha = 255
                big.setShadowLayer(16 * density, 0f, 3 * density, Color.argb(150, 0, 0, 0))
                c.drawText(DIGITS[n], w / 2, cy + big.textSize * 0.36f, big)
                big.clearShadowLayer()
            }
        }
        roundFlash += dt
        if (roundFlash < 1.6f || e.state == EngineState.ROUND_CLEAR) {
            val a = if (e.state == EngineState.ROUND_CLEAR) 1f else (1 - roundFlash / 1.6f).coerceIn(0f, 1f)
            big.textSize = h * 0.04f
            big.color = gold
            big.alpha = (255 * a).toInt()
            big.setShadowLayer(12 * density, 0f, 2 * density, Color.argb(150, 0, 0, 0))
            val text = if (e.roundsCleared <= 1) "SONG CLEARED!" else "ROUND CLEARED!"
            c.drawText(text, w / 2, h * 0.34f, big)
            big.clearShadowLayer()
        }

        // Pause button: a glass circle.
        // Not shown while waiting for START: there is nothing to pause yet, and a tap there then belongs to the board.
        if (e.state == EngineState.PLAYING || e.state == EngineState.COUNTDOWN) {
            fill.color = Color.BLACK
            fill.alpha = 70
            c.drawCircle(pauseRect.centerX(), pauseRect.centerY(), pauseRect.width() / 2, fill)
            stroke.color = Color.WHITE
            stroke.alpha = 70
            stroke.strokeWidth = 1.2f * density
            c.drawCircle(pauseRect.centerX(), pauseRect.centerY(), pauseRect.width() / 2, stroke)
            fill.color = Color.WHITE
            fill.alpha = 255
            val bw = pauseRect.width() * 0.11f
            val bh = pauseRect.height() * 0.36f
            val cx = pauseRect.centerX(); val cy = pauseRect.centerY()
            c.drawRoundRect(cx - bw * 1.8f, cy - bh / 2, cx - bw * 0.6f, cy + bh / 2, density, density, fill)
            c.drawRoundRect(cx + bw * 0.6f, cy - bh / 2, cx + bw * 1.8f, cy + bh / 2, density, density, fill)
        }
        if (showFps) {
            val f = fps.toInt()
            if (f != fpsShown) { fpsShown = f; fpsText = "$f fps" }
            label.textAlign = Paint.Align.RIGHT
            label.textSize = h * 0.016f
            label.color = Color.WHITE
            label.alpha = 200
            c.drawText(fpsText, w - 10 * density, h * 0.05f, label)
            label.textAlign = Paint.Align.CENTER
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

    private fun blend(a: Int, b: Int, k: Float): Int {
        if (k <= 0f) return a
        if (k >= 1f) return b
        val r = (Color.red(a) + (Color.red(b) - Color.red(a)) * k).toInt()
        val g = (Color.green(a) + (Color.green(b) - Color.green(a)) * k).toInt()
        val bl = (Color.blue(a) + (Color.blue(b) - Color.blue(a)) * k).toInt()
        return Color.rgb(r, g, bl)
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

    private companion object {
        const val SPARK = 0
        const val DOT = 1
        const val CONFETTI = 2
        val DIGITS = Array(10) { it.toString() }
    }
}
