package com.lanefall.game.data

import com.lanefall.game.core.Difficulty
import com.lanefall.game.core.GameStats
import kotlin.math.max
import kotlin.random.Random

/** Pure edits of the library (no I/O), so they are easy to test. */
object LibraryOps {
    fun createPlaylist(lib: Library, id: String, name: String): Library =
        lib.copy(playlists = lib.playlists + Playlist(id, cleanName(name, "Playlist ${lib.playlists.size + 1}")))

    fun renamePlaylist(lib: Library, id: String, name: String): Library =
        lib.copy(playlists = lib.playlists.map { if (it.id == id) it.copy(name = cleanName(name, it.name)) else it })

    fun deletePlaylist(lib: Library, id: String): Library =
        lib.copy(playlists = lib.playlists.filterNot { it.id == id })

    /** Moves a playlist up (delta < 0) or down (delta > 0) in the list. */
    fun movePlaylist(lib: Library, id: String, delta: Int): Library {
        val i = lib.playlists.indexOfFirst { it.id == id }
        if (i < 0) return lib
        return lib.copy(playlists = move(lib.playlists, i, i + delta))
    }

    fun addSongs(lib: Library, playlistId: String, songIds: List<String>): Library =
        editPlaylist(lib, playlistId) { p ->
            val known = lib.songs.map { it.id }.toSet()
            p.copy(songIds = p.songIds + songIds.distinct().filter { it in known && it !in p.songIds })
        }

    fun removeSongAt(lib: Library, playlistId: String, index: Int): Library =
        editPlaylist(lib, playlistId) { p ->
            if (index !in p.songIds.indices) p else p.copy(songIds = p.songIds.filterIndexed { i, _ -> i != index })
        }

    fun moveSong(lib: Library, playlistId: String, from: Int, to: Int): Library =
        editPlaylist(lib, playlistId) { p -> p.copy(songIds = move(p.songIds, from, to)) }

    /** Shuffles the saved order of a playlist. */
    fun shuffleSongs(lib: Library, playlistId: String, random: Random = Random): Library =
        editPlaylist(lib, playlistId) { p -> p.copy(songIds = p.songIds.shuffled(random)) }

    /** The order to play a playlist in: saved order, or a fresh shuffle that leaves the saved order alone. */
    fun playOrder(lib: Library, playlistId: String, shuffle: Boolean, random: Random = Random): List<String> {
        val p = lib.playlists.firstOrNull { it.id == playlistId } ?: return emptyList()
        val ids = p.songIds.filter { id -> lib.songs.any { it.id == id } }
        return if (shuffle) ids.shuffled(random) else ids
    }

    fun deleteSong(lib: Library, songId: String): Library = lib.copy(
        songs = lib.songs.filterNot { it.id == songId },
        playlists = lib.playlists.map { p -> p.copy(songIds = p.songIds.filterNot { it == songId }) },
        scores = lib.scores.filterKeys { !it.startsWith("$songId|") },
    )

    fun renameSong(lib: Library, songId: String, title: String, artist: String): Library = lib.copy(
        songs = lib.songs.map {
            if (it.id == songId) it.copy(title = cleanName(title, it.title), artist = artist.trim()) else it
        },
    )

    /** Keeps the best of each figure separately and counts the play. */
    fun recordScore(lib: Library, songId: String, d: Difficulty, s: GameStats): Library {
        val key = Library.scoreKey(songId, d)
        val old = lib.scores[key] ?: BestScore()
        val merged = BestScore(
            score = max(old.score, s.score),
            stars = max(old.stars, s.stars),
            crowns = max(old.crowns, s.crowns),
            accuracy = max(old.accuracy, s.accuracy),
            maxCombo = max(old.maxCombo, s.maxCombo),
            plays = old.plays + 1,
        )
        return lib.copy(scores = lib.scores + (key to merged))
    }

    fun <T> move(list: List<T>, from: Int, to: Int): List<T> {
        if (from !in list.indices) return list
        val target = to.coerceIn(0, list.size - 1)
        if (target == from) return list
        val m = list.toMutableList()
        val item = m.removeAt(from)
        m.add(target, item)
        return m
    }

    private fun editPlaylist(lib: Library, id: String, f: (Playlist) -> Playlist): Library =
        lib.copy(playlists = lib.playlists.map { if (it.id == id) f(it) else it })

    private fun cleanName(name: String, fallback: String): String {
        val n = name.trim().replace(Regex("\\s+"), " ")
        return if (n.isEmpty()) fallback else n.take(80)
    }
}
