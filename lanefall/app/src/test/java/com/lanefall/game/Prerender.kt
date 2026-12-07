package com.lanefall.game

import com.lanefall.game.data.Library
import com.lanefall.game.data.Song
import com.lanefall.game.gen.BuiltinSongs
import com.lanefall.game.gen.ChartBuilder
import kotlinx.serialization.json.Json
import org.junit.Assume.assumeTrue
import org.junit.Test
import java.io.File
import java.nio.ByteBuffer
import java.nio.ByteOrder

/** Test helper: writes the built-in songs as the app would, for seeding a slow emulator. */
class Prerender {
    @Test fun write() {
        val out = System.getenv("LANEFALL_OUT") ?: ""
        assumeTrue(out.isNotEmpty())
        val json = Json { ignoreUnknownKeys = true; encodeDefaults = true }
        val songs = File(out, "songs").apply { mkdirs() }
        val charts = File(out, "charts").apply { mkdirs() }
        val entries = BuiltinSongs.songs.mapIndexed { i, s ->
            val pcm = BuiltinSongs.render(s)
            val bb = ByteBuffer.allocate(44 + pcm.size * 2).order(ByteOrder.LITTLE_ENDIAN)
            bb.put("RIFF".toByteArray()).putInt(36 + pcm.size * 2).put("WAVE".toByteArray())
            bb.put("fmt ".toByteArray()).putInt(16).putShort(1).putShort(2).putInt(BuiltinSongs.SAMPLE_RATE)
                .putInt(BuiltinSongs.SAMPLE_RATE * 4).putShort(4).putShort(16)
            bb.put("data".toByteArray()).putInt(pcm.size * 2)
            for (v in pcm) bb.putShort(v)
            File(songs, "${s.id}.wav").writeBytes(bb.array())
            File(charts, "${s.id}.json").writeText(json.encodeToString(com.lanefall.game.core.ChartSet.serializer(), BuiltinSongs.charts(s)))
            Song(id = s.id, title = s.title, artist = "Lanefall Originals", fileName = "${s.id}.wav",
                duration = s.duration, bpm = s.bpm, builtin = true, addedAt = i.toLong(), genVersion = ChartBuilder.VERSION)
        }
        File(out, "library.json").writeText(json.encodeToString(Library.serializer(), Library(songs = entries)))
    }
}
