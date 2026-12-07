package com.lanefall.game.core

import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable

/** Number of lanes on the board. */
const val LANES = 4

@Serializable
enum class NoteType {
    /** A short tile: tap once. */
    @SerialName("t") TAP,
    /** A long tile: press and hold until its end. */
    @SerialName("h") HOLD,
    /** One segment of a slide chain: swipe across the chain in one gesture. */
    @SerialName("s") SLIDE,
}

@Serializable
enum class Difficulty(val label: String, val baseTravel: Double) {
    EASY("Easy", 2.05),
    NORMAL("Normal", 1.65),
    HARD("Hard", 1.32),
    EXPERT("Expert", 1.06);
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
