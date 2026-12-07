package com.lanefall.game.spotify

import java.text.Normalizer
import kotlin.math.abs
import kotlin.math.max
import kotlin.math.min

/** An audio file on the phone (or a song already in Lanefall) that a Spotify track might match. */
data class LocalAudio(
    val key: String,
    val title: String,
    val artist: String,
    val fileName: String,
    val durationMs: Long,
    /** content:// URI for files on the phone; null for songs already in the library. */
    val uri: String?,
    val librarySongId: String? = null,
)

data class Match(val audio: LocalAudio, val score: Double)

/** Fuzzy title/artist matching that copes with "feat.", remaster tags, accents and file names. */
object LocalMatcher {
    const val ACCEPT = 0.62
    const val CONFIDENT = 0.8

    private val bracketJunk = Regex(
        """[(\[][^)\]]*(feat|ft\.|with |remaster|version|edit|live|mono|stereo|explicit|clean|bonus|deluxe|from |official|audio|video|lyric)[^)\]]*[)\]]""",
        RegexOption.IGNORE_CASE,
    )
    private val dashJunk = Regex(
        """\s+-\s+.*(remaster|version|edit|live|mono|stereo|mix|demo|radio|single|bonus).*$""",
        RegexOption.IGNORE_CASE,
    )
    private val featJunk = Regex("""\s(feat\.?|ft\.?|featuring)\s.*$""", RegexOption.IGNORE_CASE)
    private val trackNo = Regex("""^\s*\d{1,3}\s*[-._)]\s*""")

    fun normalize(s: String): String {
        var t = Normalizer.normalize(s, Normalizer.Form.NFD).replace(Regex("\\p{M}+"), "")
        t = t.replace(bracketJunk, " ").replace(dashJunk, "").replace(featJunk, "")
        t = t.lowercase().replace("&", " and ").replace(Regex("[^\\p{L}\\p{N}]+"), " ")
        return t.trim().replace(Regex("\\s+"), " ")
    }

    private fun tokens(s: String) = s.split(' ').filter { it.isNotEmpty() }.toSet()

    fun levenshteinRatio(a: String, b: String): Double {
        if (a == b) return 1.0
        if (a.isEmpty() || b.isEmpty()) return 0.0
        var prev = IntArray(b.length + 1) { it }
        var cur = IntArray(b.length + 1)
        for (i in 1..a.length) {
            cur[0] = i
            for (j in 1..b.length) {
                val cost = if (a[i - 1] == b[j - 1]) 0 else 1
                cur[j] = min(min(cur[j - 1] + 1, prev[j] + 1), prev[j - 1] + cost)
            }
            val t = prev; prev = cur; cur = t
        }
        return 1.0 - prev[b.length].toDouble() / max(a.length, b.length)
    }

    /** Similarity of two already-normalised strings, 0..1. */
    fun similarity(a: String, b: String): Double {
        if (a.isEmpty() || b.isEmpty()) return 0.0
        val ta = tokens(a)
        val tb = tokens(b)
        val inter = ta.intersect(tb).size.toDouble()
        val jaccard = inter / ta.union(tb).size
        val containment = inter / min(ta.size, tb.size)
        return max(levenshteinRatio(a, b), max(jaccard, containment * 0.9))
    }

    fun score(track: SpotifyTrack, local: LocalAudio): Double {
        val title = normalize(track.title)
        val artists = track.artists.map { normalize(it) }.filter { it.isNotEmpty() }
        val baseName = local.fileName.substringBeforeLast('.').replace(trackNo, "")
        val fileNorm = normalize(baseName)
        val localTitle = normalize(local.title)
        val localArtist = normalize(local.artist.takeUnless { it.equals("<unknown>", true) } ?: "")

        var titleSim = similarity(title, localTitle)
        // File names are often "Artist - Title" or just "Title".
        val parts = baseName.split(" - ", limit = 2)
        val fileTitle = normalize(if (parts.size == 2) parts[1] else baseName)
        val fileArtist = if (parts.size == 2) normalize(parts[0]) else ""
        titleSim = max(titleSim, similarity(title, fileTitle))
        if (fileNorm.contains(title) && title.length >= 4) titleSim = max(titleSim, 0.9)

        var artistSim = 0.0
        var artistKnown = false
        for (a in artists) {
            if (localArtist.isNotEmpty()) { artistKnown = true; artistSim = max(artistSim, similarity(a, localArtist)) }
            if (fileArtist.isNotEmpty()) { artistKnown = true; artistSim = max(artistSim, similarity(a, fileArtist)) }
            if (a.length >= 3 && fileNorm.contains(a)) { artistKnown = true; artistSim = max(artistSim, 0.95) }
        }
        var s = if (artistKnown) 0.68 * titleSim + 0.32 * artistSim else 0.9 * titleSim
        if (track.durationMs > 0 && local.durationMs > 0) {
            val d = abs(track.durationMs - local.durationMs) / 1000.0
            s += when {
                d <= 3 -> 0.06
                d <= 10 -> 0.0
                d <= 30 -> -0.08
                else -> -0.2
            }
        }
        if (titleSim < 0.5) s = min(s, titleSim)
        return s.coerceIn(0.0, 1.0)
    }

    /** Best candidates for a track, best first, only those above [floor]. */
    fun candidates(track: SpotifyTrack, pool: List<LocalAudio>, limit: Int = 5, floor: Double = 0.45): List<Match> =
        pool.asSequence()
            .map { Match(it, score(track, it)) }
            .filter { it.score >= floor }
            .sortedByDescending { it.score }
            .take(limit)
            .toList()

    /** Picks a match per track, never using one file twice. Library songs win ties. */
    fun matchAll(tracks: List<SpotifyTrack>, pool: List<LocalAudio>): List<Match?> {
        val all = tracks.map { candidates(it, pool) }
        val used = HashSet<String>()
        val result = arrayOfNulls<Match>(tracks.size)
        // Assign the most confident pairs first.
        val order = all.indices.sortedByDescending { all[it].firstOrNull()?.score ?: 0.0 }
        for (i in order) {
            val pick = all[i].filter { it.score >= ACCEPT && it.audio.key !in used }
                .maxWithOrNull(compareBy<Match> { it.score + if (it.audio.librarySongId != null) 0.02 else 0.0 })
            if (pick != null) { result[i] = pick; used.add(pick.audio.key) }
        }
        return result.toList()
    }
}
