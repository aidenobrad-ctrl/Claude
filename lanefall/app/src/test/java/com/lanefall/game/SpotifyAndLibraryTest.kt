package com.lanefall.game

import com.lanefall.game.core.Difficulty
import com.lanefall.game.core.GameStats
import com.lanefall.game.data.Library
import com.lanefall.game.data.LibraryOps
import com.lanefall.game.data.Song
import com.lanefall.game.gen.Calibration
import com.lanefall.game.spotify.LocalAudio
import com.lanefall.game.spotify.LocalMatcher
import com.lanefall.game.spotify.Spotify
import com.lanefall.game.spotify.SpotifyKind
import com.lanefall.game.spotify.SpotifyTrack
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import kotlin.random.Random

class SpotifyAndLibraryTest {
    private fun fixture(name: String) = javaClass.classLoader!!.getResource("spotify/$name")!!.readText()

    @Test
    fun parsesEveryLinkShape() {
        val id = "37i9dQZF1DXcBWIGoYBM5M"
        for (s in listOf(
            "https://open.spotify.com/playlist/$id?si=abc123",
            "https://open.spotify.com/intl-de/playlist/$id",
            "https://open.spotify.com/embed/playlist/$id?utm_source=generator",
            "spotify:playlist:$id",
            "Listen to Today's Top Hits on Spotify: https://open.spotify.com/playlist/$id",
        )) {
            val r = Spotify.parseLink(s)
            assertNotNull(s, r)
            assertEquals(SpotifyKind.PLAYLIST, r!!.kind)
            assertEquals(id, r.id)
        }
        assertEquals(SpotifyKind.TRACK, Spotify.parseLink("https://open.spotify.com/track/4cOdK2wGLETKBW3PvgPWqT")!!.kind)
        assertEquals(SpotifyKind.ALBUM, Spotify.parseLink("https://open.spotify.com/album/4aawyAB9vmqN3uQ7FjRGTy?si=x")!!.kind)
        assertNull(Spotify.parseLink("https://open.spotify.com/artist/0gxyHStUsqpMadRV0Di1Qt"))
        assertNull(Spotify.parseLink("hello"))
        assertEquals("https://spotify.link/AbC123xyz", Spotify.shortLink("look https://spotify.link/AbC123xyz ok"))
    }

    @Test
    fun readsTitlesAndArtistsFromEmbedPages() {
        val pl = Spotify.parseEmbedHtml(fixture("playlist_embed.html"), SpotifyKind.PLAYLIST)
        assertEquals("Today’s Top Hits", pl.name)
        assertTrue(pl.tracks.size >= 5)
        assertEquals("DtMF", pl.tracks[0].title)
        assertEquals(listOf("Bad Bunny"), pl.tracks[0].artists)
        assertTrue(pl.tracks[1].artists.size >= 3)
        assertTrue(pl.tracks.all { it.durationMs > 60_000 })

        val al = Spotify.parseEmbedHtml(fixture("album_embed.html"), SpotifyKind.ALBUM)
        assertEquals("Global Warming", al.name)
        assertEquals(listOf("Pitbull", "Sensato"), al.tracks[0].artists)

        val tr = Spotify.parseEmbedHtml(fixture("track_embed.html"), SpotifyKind.TRACK)
        assertEquals(1, tr.tracks.size)
        assertEquals("Never Gonna Give You Up", tr.tracks[0].title)
        assertEquals(listOf("Rick Astley"), tr.tracks[0].artists)
    }

    @Test
    fun matchesLocalFilesFuzzily() {
        val pool = listOf(
            LocalAudio("1", "Never Gonna Give You Up (2022 Remaster)", "Rick Astley", "rick.mp3", 213_000, "content://1"),
            LocalAudio("2", "Global Warming", "Pitbull feat. Sensato", "01 - Global Warming.flac", 85_000, "content://2"),
            LocalAudio("3", "Track 07", "<unknown>", "Bad Bunny - DtMF.m4a", 237_000, "content://3"),
            LocalAudio("4", "Señorita", "Shawn Mendes", "senorita.ogg", 190_000, "content://4"),
            LocalAudio("5", "Something Else Entirely", "Nobody", "x.wav", 200_000, "content://5"),
        )
        val tracks = listOf(
            SpotifyTrack("Never Gonna Give You Up", listOf("Rick Astley"), 213_560, "a"),
            SpotifyTrack("Global Warming (feat. Sensato)", listOf("Pitbull", "Sensato"), 85_400, "b"),
            SpotifyTrack("DtMF", listOf("Bad Bunny"), 237_117, "c"),
            SpotifyTrack("Senorita", listOf("Shawn Mendes", "Camila Cabello"), 191_000, "d"),
            SpotifyTrack("Housewife", listOf("Tate McRae"), 180_000, "e"),
        )
        val m = LocalMatcher.matchAll(tracks, pool)
        assertEquals("1", m[0]?.audio?.key)
        assertEquals("2", m[1]?.audio?.key)
        assertEquals("3", m[2]?.audio?.key)
        assertEquals("4", m[3]?.audio?.key)
        assertNull("no false match", m[4])
        assertTrue(m[0]!!.score >= LocalMatcher.CONFIDENT)
    }

    @Test
    fun normalizesTitles() {
        assertEquals("global warming", LocalMatcher.normalize("Global Warming (feat. Sensato)"))
        assertEquals("hey jude", LocalMatcher.normalize("Hey Jude - Remastered 2015"))
        assertEquals("senorita", LocalMatcher.normalize("Señorita"))
        assertEquals("rock and roll", LocalMatcher.normalize("Rock & Roll"))
    }

    private fun lib(): Library {
        val songs = (1..4).map { Song("s$it", "Song $it", fileName = "f$it.mp3", duration = 100.0, bpm = 120.0) }
        return Library(songs = songs)
    }

    @Test
    fun playlistCreateRenameReorderDeleteShuffle() {
        var l = lib()
        l = LibraryOps.createPlaylist(l, "p1", "  Road   trip ")
        l = LibraryOps.createPlaylist(l, "p2", "")
        assertEquals("Road trip", l.playlists[0].name)
        assertEquals("Playlist 2", l.playlists[1].name)
        l = LibraryOps.renamePlaylist(l, "p1", "Gym")
        assertEquals("Gym", l.playlists[0].name)
        l = LibraryOps.movePlaylist(l, "p2", -1)
        assertEquals(listOf("p2", "p1"), l.playlists.map { it.id })

        l = LibraryOps.addSongs(l, "p1", listOf("s1", "s2", "s3", "s1", "missing"))
        assertEquals(listOf("s1", "s2", "s3"), l.playlists.first { it.id == "p1" }.songIds)
        l = LibraryOps.moveSong(l, "p1", 0, 2)
        assertEquals(listOf("s2", "s3", "s1"), l.playlists.first { it.id == "p1" }.songIds)
        l = LibraryOps.removeSongAt(l, "p1", 1)
        assertEquals(listOf("s2", "s1"), l.playlists.first { it.id == "p1" }.songIds)

        l = LibraryOps.addSongs(l, "p1", listOf("s3", "s4"))
        val saved = l.playlists.first { it.id == "p1" }.songIds
        val shuffled = LibraryOps.playOrder(l, "p1", shuffle = true, random = Random(1))
        assertEquals(saved.toSet(), shuffled.toSet())
        assertEquals("play order shuffle leaves the saved order", saved, l.playlists.first { it.id == "p1" }.songIds)
        assertEquals(saved, LibraryOps.playOrder(l, "p1", shuffle = false))
        val l2 = LibraryOps.shuffleSongs(l, "p1", Random(5))
        assertEquals(saved.toSet(), l2.playlists.first { it.id == "p1" }.songIds.toSet())

        // Deleting a song removes it everywhere.
        l = LibraryOps.deleteSong(l, "s1")
        assertTrue(l.playlists.none { "s1" in it.songIds })
        l = LibraryOps.deletePlaylist(l, "p1")
        assertEquals(listOf("p2"), l.playlists.map { it.id })
    }

    @Test
    fun highScoresKeepTheBest() {
        var l = lib()
        fun stats(score: Int, stars: Int, acc: Double) = GameStats(score, stars, 0, 1, 0, 0, 10, acc, 1, 0, true)
        l = LibraryOps.recordScore(l, "s1", Difficulty.HARD, stats(100, 2, 0.9))
        l = LibraryOps.recordScore(l, "s1", Difficulty.HARD, stats(80, 3, 0.95))
        val b = l.best("s1", Difficulty.HARD)!!
        assertEquals(100, b.score)
        assertEquals(3, b.stars)
        assertEquals(0.95, b.accuracy, 1e-9)
        assertEquals(2, b.plays)
        assertNull(l.best("s1", Difficulty.EASY))
    }

    @Test
    fun calibrationFindsTheLag() {
        val taps = Calibration.clickTimes.map { it + 0.045 + (if (it.toInt() % 2 == 0) 0.008 else -0.008) }
        assertEquals(45.0, Calibration.estimateOffsetMs(taps)!!.toDouble(), 6.0)
        assertNull(Calibration.estimateOffsetMs(taps.take(5)))
        val track = Calibration.clickTrack()
        assertTrue(track.size > Calibration.SAMPLE_RATE * 2 * 15)
    }
}
