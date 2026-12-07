package com.lanefall.game

import com.lanefall.game.spotify.Spotify
import com.lanefall.game.spotify.SpotifyKind
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Assume.assumeTrue
import org.junit.Test

/**
 * Talks to the real Spotify embed pages. Skipped unless LANEFALL_LIVE=1 so the
 * normal test run stays offline.
 */
class SpotifyLiveTest {
    private fun live() = assumeTrue(System.getenv("LANEFALL_LIVE") == "1")

    @Test fun track() {
        live()
        val l = Spotify.fetch("https://open.spotify.com/track/4cOdK2wGLETKBW3PvgPWqT?si=abc")
        println("TRACK: ${l.name} / ${l.owner} / ${l.tracks}")
        assertEquals(SpotifyKind.TRACK, l.kind)
        assertEquals(1, l.tracks.size)
        assertTrue(l.tracks[0].title.isNotBlank() && l.tracks[0].artists.isNotEmpty())
    }

    @Test fun album() {
        live()
        val l = Spotify.fetch("https://open.spotify.com/album/2noRn2Aes5aoNVsU6iWThc")
        println("ALBUM: ${l.name} / ${l.owner} / ${l.tracks.size} tracks: ${l.tracks.take(3)}")
        assertTrue(l.tracks.size > 5)
    }

    @Test fun playlist() {
        live()
        val l = Spotify.fetch("spotify:playlist:37i9dQZF1DXcBWIGoYBM5M")
        println("PLAYLIST: ${l.name} / ${l.owner} / ${l.tracks.size} tracks: ${l.tracks.take(3)}")
        assertTrue(l.tracks.size > 10)
        assertTrue(l.tracks.all { it.title.isNotBlank() && it.artists.isNotEmpty() })
    }
}
