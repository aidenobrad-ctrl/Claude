package com.lanefall.game.spotify

import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.longOrNull
import java.io.IOException
import java.net.HttpURLConnection
import java.net.URL

enum class SpotifyKind { TRACK, ALBUM, PLAYLIST }

data class SpotifyRef(val kind: SpotifyKind, val id: String) {
    val embedUrl: String get() = "https://open.spotify.com/embed/${kind.name.lowercase()}/$id"
}

data class SpotifyTrack(val title: String, val artists: List<String>, val durationMs: Long, val id: String?) {
    val artistLine: String get() = artists.joinToString(", ")
}

data class SpotifyList(val kind: SpotifyKind, val name: String, val owner: String, val tracks: List<SpotifyTrack>)

/**
 * Reads song titles and artists from public Spotify links. Only page metadata
 * is read; no audio (not even previews) is fetched.
 */
object Spotify {
    private val ID = Regex("[A-Za-z0-9]{22}")
    private val URL_RE = Regex("""open\.spotify\.com/(?:intl-[a-zA-Z-]+/)?(?:embed/)?(track|album|playlist)/([A-Za-z0-9]{22})""")
    private val URI_RE = Regex("""spotify:(track|album|playlist):([A-Za-z0-9]{22})""")
    private val SHORT_RE = Regex("""https?://(?:spotify\.link|spotify\.app\.link)/[A-Za-z0-9_-]+""")
    private val json = Json { ignoreUnknownKeys = true }

    /** Finds a track/album/playlist link or URI anywhere in [text] (e.g. a share message). */
    fun parseLink(text: String): SpotifyRef? {
        val m = URL_RE.find(text) ?: URI_RE.find(text) ?: return null
        val kind = SpotifyKind.valueOf(m.groupValues[1].uppercase())
        val id = m.groupValues[2]
        return if (ID.matches(id)) SpotifyRef(kind, id) else null
    }

    fun shortLink(text: String): String? = SHORT_RE.find(text)?.value

    /** Parses the JSON that Spotify's embed page carries. */
    fun parseEmbedHtml(html: String, kind: SpotifyKind): SpotifyList {
        val start = html.indexOf("<script id=\"__NEXT_DATA__\"")
        if (start < 0) throw IOException("Spotify page had no song data (it may be private or region-locked)")
        val open = html.indexOf('>', start) + 1
        val close = html.indexOf("</script>", open)
        if (open <= 0 || close < 0) throw IOException("Spotify page could not be read")
        val root = json.parseToJsonElement(html.substring(open, close))
        val entity = root.path("props", "pageProps", "state", "data", "entity") as? JsonObject
            ?: throw IOException("Spotify page had no song data")
        val name = entity.str("name") ?: entity.str("title") ?: "Spotify"
        return when (kind) {
            SpotifyKind.TRACK -> {
                val artists = (entity["artists"] as? JsonArray)?.mapNotNull { (it as? JsonObject)?.str("name") }.orEmpty()
                val t = SpotifyTrack(name, artists, entity.long("duration") ?: 0L, entity.str("id"))
                SpotifyList(kind, name, artists.joinToString(", "), listOf(t))
            }
            else -> {
                val list = (entity["trackList"] as? JsonArray).orEmpty().mapNotNull { el ->
                    val o = el as? JsonObject ?: return@mapNotNull null
                    val title = o.str("title") ?: return@mapNotNull null
                    val artists = splitArtists(o.str("subtitle") ?: "")
                    val id = o.str("uri")?.substringAfterLast(':')
                    SpotifyTrack(title, artists, o.long("duration") ?: 0L, id)
                }
                SpotifyList(kind, name, entity.str("subtitle") ?: "", list)
            }
        }
    }

    /** The embed page lists artists as "A,&nbsp;B". */
    fun splitArtists(s: String): List<String> =
        s.replace(' ', ' ').split(",").map { it.trim() }.filter { it.isNotEmpty() }

    // -------------------------------------------------------------- network (only feature that uses it)

    private const val UA = "Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0 Mobile Safari/537.36"

    private fun get(url: String): Pair<String, String> {
        val c = URL(url).openConnection() as HttpURLConnection
        c.connectTimeout = 15000
        c.readTimeout = 20000
        c.instanceFollowRedirects = true
        c.setRequestProperty("User-Agent", UA)
        c.setRequestProperty("Accept-Language", "en")
        try {
            val code = c.responseCode
            if (code == 404) throw IOException("Spotify says this link does not exist (404)")
            if (code !in 200..299) throw IOException("Spotify answered with error $code")
            val body = c.inputStream.bufferedReader().use { it.readText() }
            return c.url.toString() to body
        } finally {
            c.disconnect()
        }
    }

    /** Resolves short links, then reads the embed page. Blocking: call off the main thread. */
    fun fetch(text: String): SpotifyList {
        var ref = parseLink(text)
        if (ref == null) {
            val short = shortLink(text) ?: throw IOException("That doesn't look like a Spotify track, album or playlist link")
            val (finalUrl, body) = get(short)
            ref = parseLink(finalUrl) ?: parseLink(body)
                ?: throw IOException("Could not follow the short Spotify link")
        }
        val (_, html) = get(ref.embedUrl)
        return parseEmbedHtml(html, ref.kind)
    }

    private fun JsonElement.path(vararg keys: String): JsonElement? {
        var cur: JsonElement? = this
        for (k in keys) cur = (cur as? JsonObject)?.get(k)
        return cur
    }

    private fun JsonObject.str(k: String): String? = (this[k] as? JsonPrimitive)?.contentOrNull
    private fun JsonObject.long(k: String): Long? = (this[k] as? JsonPrimitive)?.longOrNull
}
