package com.lanefall.game.core

import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable

/** Number of lanes on the board. */
const val LANES = 4

/** Height of the hit line from the top, as a fraction of the screen height. */
const val HIT_LINE_FRACTION = 0.80f

/** Height of a tap tile, as a fraction of the screen height. */
const val TILE_HEIGHT_FRACTION = 0.19f

/** Seconds of song time that one tile covers on screen when tiles take [travel] s to fall. */
fun tileSeconds(travel: Double): Double = travel * TILE_HEIGHT_FRACTION / HIT_LINE_FRACTION

@Serializable
enum class NoteType {
    /** A short tile: tap once. */
    @SerialName("t") TAP,
    /** A long tile: press and hold until its end. */
    @SerialName("h") HOLD,
    /** One segment of a slide chain: swipe across the chain in one gesture. */
    @SerialName("s") SLIDE,
}

/**
 * [baseTravel] is how many seconds a tile takes to fall from the top of the
 * screen to the hit line. Harder levels are mostly harder because tiles fall
 * faster, not because there are more of them.
 */
@Serializable
enum class Difficulty(val label: String, val baseTravel: Double) {
    EASY("Easy", 2.05),
    NORMAL("Normal", 1.65),
    HARD("Hard", 1.18),
    EXPERT("Expert", 0.88);
}

/**
 * One note in a chart. Times are seconds from the start of the audio.
 * [end] is the release time for holds (equal to [t] otherwise).
 * Slide segments share a [group] and are numbered by [seg] from 0.
 */
@Serializable
data class NoteSpec(
    val t: Double,
    val lane: Int,
    val type: NoteType = NoteType.TAP,
    val end: Double = t,
    val group: Int = -1,
    val seg: Int = 0,
)

@Serializable
data class Chart(
    val difficulty: Difficulty,
    val bpm: Double,
    /** Seconds the tiles take to fall from the top of the screen to the hit line at 1x speed. */
    val travel: Double,
    /** Length of the audio in seconds. */
    val duration: Double,
    val notes: List<NoteSpec>,
) {
    val beat: Double get() = 60.0 / bpm
}

/** All four difficulties generated for one song. */
@Serializable
data class ChartSet(
    val version: Int,
    val bpm: Double,
    val charts: Map<Difficulty, Chart>,
)
