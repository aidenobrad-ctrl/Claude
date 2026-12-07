package com.lanefall.game.data

import com.lanefall.game.core.Difficulty
import kotlinx.serialization.Serializable

@Serializable
data class Song(
    val id: String,
    val title: String,
    val artist: String = "",
    /** Audio file name inside the app's songs folder. */
    val fileName: String,
    val duration: Double,
    val bpm: Double,
    val builtin: Boolean = false,
    val addedAt: Long = 0,
    /** Generator version the stored levels were built with. */
    val genVersion: Int = 0,
    val originalName: String = "",
    /** Where the file was imported from (content URI), to avoid importing it twice. */
    val source: String = "",
)

@Serializable
data class Playlist(
    val id: String,
    val name: String,
    val songIds: List<String> = emptyList(),
)

@Serializable
data class BestScore(
    val score: Int = 0,
    val stars: Int = 0,
    val crowns: Int = 0,
    val accuracy: Double = 0.0,
    val maxCombo: Int = 0,
    val plays: Int = 0,
)

@Serializable
data class Library(
    val songs: List<Song> = emptyList(),
    val playlists: List<Playlist> = emptyList(),
    /** Keyed by "songId|DIFFICULTY". */
    val scores: Map<String, BestScore> = emptyMap(),
) {
    fun song(id: String) = songs.firstOrNull { it.id == id }
    fun best(songId: String, d: Difficulty): BestScore? = scores[scoreKey(songId, d)]

    companion object {
        fun scoreKey(songId: String, d: Difficulty) = "$songId|${d.name}"
    }
}

data class Settings(
    /** Positive when tiles should arrive later (your audio output is late). */
    val offsetMs: Int = 0,
    /** Revives allowed per run; -1 means unlimited. */
    val reviveLimit: Int = 3,
    val strict: Boolean = true,
    val endless: Boolean = true,
    val speed: Float = 1.0f,
    val showFps: Boolean = false,
    val haptics: Boolean = true,
    val lastDifficulty: Difficulty = Difficulty.NORMAL,
)
