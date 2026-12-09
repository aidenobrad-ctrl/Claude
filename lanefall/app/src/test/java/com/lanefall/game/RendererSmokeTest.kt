package com.lanefall.game

import android.graphics.Canvas
import com.lanefall.game.core.EngineListener
import com.lanefall.game.core.EngineState
import com.lanefall.game.core.GameEngine
import com.lanefall.game.core.NoteType
import com.lanefall.game.game.Fingers
import com.lanefall.game.game.Renderer
import com.lanefall.game.gen.BuiltinSongs
import org.junit.Assert.assertEquals
import org.junit.Test

/**
 * Draws every frame of each built-in chart (played perfectly, then a failed run)
 * against the stub Canvas, so any exception in the drawing code fails the build.
 */
class RendererSmokeTest {
    private object Quiet : EngineListener

    private val fingers = Fingers()

    private fun frame(r: Renderer, e: GameEngine, c: Canvas, t: Double, pressed: BooleanArray) {
        val pps = r.pps(e)
        e.tileTime = (r.tileH / pps).toDouble()
        e.touchPadTime = (r.laneW * 0.12f / pps).toDouble()
        fingers.markSliding(e)
        r.draw(c, e, e.displayTime(t), t, 1f / 60, pressed, 60f, true, fingers)
    }

    @Test
    fun drawsWholeSongsWithoutErrors() {
        val c = Canvas()
        val song = BuiltinSongs.songs.first()
        for ((_, chart) in BuiltinSongs.charts(song).charts) {
            val r = Renderer(2.75f)
            r.setSize(1080, 2340)
            val e = GameEngine(chart)
            e.listener = Quiet
            r.bind(e)
            val pressed = BooleanArray(4)
            frame(r, e, c, 0.0, pressed) // READY with the start tile
            e.pointerDown(0, e.startLane, e.startTime, e.startTime)
            val byTime = e.notes.sortedBy { it.t }
            val releases = ArrayList<Pair<Double, Int>>()
            val slidePointers = HashMap<Int, Int>()
            var t = e.startTime
            var idx = 0
            var pointer = 10
            while (e.state == EngineState.PLAYING && t < chart.duration + 5) {
                while (idx < byTime.size && byTime[idx].t <= t) {
                    val n = byTime[idx]
                    if (n.type == NoteType.SLIDE && n.slidePrev != null) {
                        val p = slidePointers[n.spec.group]!!
                        e.pointerMove(p, n.lane, n.t)
                        fingers.move(p, (n.lane + 0.5f) * r.laneW, r.hitY - 40f)
                    } else {
                        val p = pointer++
                        e.pointerDown(p, n.lane, n.t, n.t)
                        fingers.down(p, (n.lane + 0.5f) * r.laneW, r.hitY - 40f)
                        pressed[n.lane] = true
                        when (n.type) {
                            NoteType.HOLD -> releases.add(n.end to p)
                            NoteType.SLIDE -> slidePointers[n.spec.group] = p
                            else -> releases.add(n.t + 0.05 to p)
                        }
                    }
                    idx++
                }
                val it = releases.iterator()
                while (it.hasNext()) {
                    val (rt, p) = it.next()
                    if (rt <= t) { e.pointerUp(p, rt); fingers.up(p); it.remove() }
                }
                e.update(t)
                frame(r, e, c, t, pressed)
                pressed.fill(false)
                t += 1.0 / 60
            }
            assertEquals(EngineState.ROUND_CLEAR, e.state)
            repeat(120) { frame(r, e, c, t, pressed); t += 1.0 / 60 }

            // A failed run: tap an empty lane, then keep drawing the miss animation.
            val f = GameEngine(chart)
            f.listener = Quiet
            r.bind(f)
            f.pointerDown(0, f.startLane, f.startTime, f.startTime)
            var ft = f.startTime
            while (f.state == EngineState.PLAYING && ft < chart.duration) {
                f.update(ft)
                frame(r, f, c, ft, pressed)
                ft += 1.0 / 60
            }
            assertEquals(EngineState.FAILED, f.state)
            repeat(120) { frame(r, f, c, ft, pressed); ft += 1.0 / 60 }
        }
    }
}
