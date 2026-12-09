package com.lanefall.game.game

import com.lanefall.game.core.GameEngine

/**
 * Where each finger is, for the glow under it and the trail behind a finger
 * dragging a slide. Fixed-size arrays: nothing is allocated while playing.
 * Written and read on the render thread only.
 */
class Fingers {
    val x = FloatArray(MAX)
    val y = FloatArray(MAX)
    val on = BooleanArray(MAX)
    val sliding = BooleanArray(MAX)
    /** Seconds since the finger went down (for the touch ripple). */
    val age = FloatArray(MAX)
    /** Recent positions, oldest first, for the slide trail. */
    val trailX = Array(MAX) { FloatArray(TRAIL) }
    val trailY = Array(MAX) { FloatArray(TRAIL) }
    val trailN = IntArray(MAX)
    private val ids = IntArray(MAX) { -1 }

    private fun slot(id: Int, create: Boolean): Int {
        for (i in 0 until MAX) if (ids[i] == id) return i
        if (!create) return -1
        for (i in 0 until MAX) if (ids[i] < 0) { ids[i] = id; return i }
        return -1
    }

    fun down(id: Int, px: Float, py: Float) {
        val i = slot(id, true)
        if (i < 0) return
        x[i] = px; y[i] = py; on[i] = true; age[i] = 0f; trailN[i] = 0
        push(i)
    }

    fun move(id: Int, px: Float, py: Float) {
        val i = slot(id, false)
        if (i < 0) return
        x[i] = px; y[i] = py
    }

    fun up(id: Int) {
        val i = slot(id, false)
        if (i < 0) return
        ids[i] = -1; on[i] = false; sliding[i] = false; trailN[i] = 0
    }

    fun clear() {
        ids.fill(-1); on.fill(false); sliding.fill(false); trailN.fill(0)
    }

    /** Called once per frame after input: records trails and which fingers follow a slide. */
    fun markSliding(e: GameEngine) {
        for (i in 0 until MAX) {
            if (!on[i]) continue
            sliding[i] = e.isSliding(ids[i])
            push(i)
        }
    }

    fun tick(dt: Float) {
        for (i in 0 until MAX) if (on[i]) age[i] += dt
    }

    private fun push(i: Int) {
        val tx = trailX[i]; val ty = trailY[i]
        if (trailN[i] == TRAIL) {
            System.arraycopy(tx, 1, tx, 0, TRAIL - 1)
            System.arraycopy(ty, 1, ty, 0, TRAIL - 1)
            trailN[i] = TRAIL - 1
        }
        tx[trailN[i]] = x[i]; ty[trailN[i]] = y[i]
        trailN[i]++
    }

    companion object {
        const val MAX = 10
        const val TRAIL = 14
    }
}
