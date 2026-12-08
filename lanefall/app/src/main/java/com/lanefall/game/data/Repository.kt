package com.lanefall.game.data

import android.content.Context
import android.media.MediaMetadataRetriever
import android.net.Uri
import android.provider.OpenableColumns
import android.util.Log
import com.lanefall.game.core.ChartSet
import com.lanefall.game.core.Difficulty
import com.lanefall.game.core.GameStats
import com.lanefall.game.gen.AudioAnalyzer
import com.lanefall.game.gen.BeatGrid
import com.lanefall.game.gen.BuiltinSongs
import com.lanefall.game.gen.ChartBuilder
import com.lanefall.game.audio.DecoderStream
import com.lanefall.game.spotify.LocalAudio
import com.lanefall.game.spotify.SpotifyTrack
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
import kotlinx.serialization.json.Json
import java.io.File
import java.io.FileOutputStream
import java.io.IOException
import java.io.RandomAccessFile
import java.util.UUID

class ImportJob(
    val id: String,
    val name: String,
    val progress: Float = 0f,
    val stage: String = "Waiting",
    val error: String? = null,
    val done: Boolean = false,
    val songId: String? = null,
)

/** Everything the app saves, all in its private storage. */
class Repository(private val ctx: Context) {
    private val root = ctx.filesDir
    private val songsDir = File(root, "songs").apply { mkdirs() }
    private val chartsDir = File(root, "charts").apply { mkdirs() }
    private val libFile = File(root, "library.json")
    private val prefs = ctx.getSharedPreferences("settings", Context.MODE_PRIVATE)
    private val mutex = Mutex()
    private val genMutex = Mutex()

    val json = Json { ignoreUnknownKeys = true; encodeDefaults = true }

    private val _library = MutableStateFlow(loadLibrary())
    val library: StateFlow<Library> = _library

    private val _settings = MutableStateFlow(loadSettings())
    val settings: StateFlow<Settings> = _settings

    private val _imports = MutableStateFlow<List<ImportJob>>(emptyList())
    val imports: StateFlow<List<ImportJob>> = _imports

    /** Non-null while the built-in songs are being prepared. */
    val builtinStatus = MutableStateFlow<String?>(null)

    /** Lives as long as the app, so imports keep going when you change screens. */
    val scope = CoroutineScope(SupervisorJob() + Dispatchers.Default)

    fun launchEdit(f: (Library) -> Library) {
        scope.launch { edit(f) }
    }

    /** Imports several files one after another in the background. */
    fun importAll(uris: List<Uri>) {
        for (u in uris) scope.launch { importAudio(u) }
    }

    // ------------------------------------------------------------ library

    private fun loadLibrary(): Library = try {
        if (libFile.exists()) json.decodeFromString(Library.serializer(), libFile.readText()) else Library()
    } catch (e: Exception) {
        Log.e(TAG, "library.json unreadable; keeping a copy and starting fresh", e)
        libFile.copyTo(File(root, "library.broken.json"), overwrite = true)
        Library()
    }

    private fun writeAtomically(file: File, text: String) {
        val tmp = File(file.parentFile, file.name + ".tmp")
        FileOutputStream(tmp).use { out ->
            out.write(text.toByteArray())
            out.fd.sync()
        }
        if (!tmp.renameTo(file)) {
            file.delete()
            if (!tmp.renameTo(file)) throw IOException("Could not save ${file.name}")
        }
    }

    suspend fun edit(f: (Library) -> Library) = withContext(Dispatchers.IO) {
        mutex.withLock {
            val next = f(_library.value)
            writeAtomically(libFile, json.encodeToString(Library.serializer(), next))
            _library.value = next
        }
    }

    fun audioFile(song: Song) = File(songsDir, song.fileName)

    fun loadCharts(songId: String): ChartSet? = try {
        val f = File(chartsDir, "$songId.json")
        if (f.exists()) json.decodeFromString(ChartSet.serializer(), f.readText()) else null
    } catch (e: Exception) {
        Log.e(TAG, "charts for $songId unreadable", e)
        null
    }

    private fun saveCharts(songId: String, set: ChartSet) =
        writeAtomically(File(chartsDir, "$songId.json"), json.encodeToString(ChartSet.serializer(), set))

    suspend fun recordScore(songId: String, d: Difficulty, stats: GameStats) =
        edit { LibraryOps.recordScore(it, songId, d, stats) }

    suspend fun deleteSong(songId: String) {
        val song = _library.value.song(songId) ?: return
        edit { LibraryOps.deleteSong(it, songId) }
        withContext(Dispatchers.IO) {
            if (!song.builtin) audioFile(song).delete()
            File(chartsDir, "$songId.json").delete()
        }
    }

    // ------------------------------------------------------------ settings

    private fun loadSettings() = Settings(
        offsetMs = prefs.getInt("offsetMs", 0),
        reviveLimit = prefs.getInt("reviveLimit", 3),
        strict = prefs.getBoolean("strict", true),
        endless = prefs.getBoolean("endless", true),
        speed = prefs.getFloat("speed", 1.0f),
        showFps = prefs.getBoolean("showFps", false),
        haptics = prefs.getBoolean("haptics", true),
        lastDifficulty = runCatching { Difficulty.valueOf(prefs.getString("lastDifficulty", "NORMAL")!!) }.getOrDefault(Difficulty.NORMAL),
    )

    fun updateSettings(f: (Settings) -> Settings) {
        val s = f(_settings.value)
        _settings.value = s
        prefs.edit()
            .putInt("offsetMs", s.offsetMs)
            .putInt("reviveLimit", s.reviveLimit)
            .putBoolean("strict", s.strict)
            .putBoolean("endless", s.endless)
            .putFloat("speed", s.speed)
            .putBoolean("showFps", s.showFps)
            .putBoolean("haptics", s.haptics)
            .putString("lastDifficulty", s.lastDifficulty.name)
            .apply()
    }

    // ------------------------------------------------------------ built-in songs

    /** Renders the built-in songs to WAV and builds their levels the first time the app runs. */
    suspend fun ensureBuiltins() = withContext(Dispatchers.Default) {
        genMutex.withLock {
            for ((i, song) in BuiltinSongs.songs.withIndex()) {
                val wav = File(songsDir, "${song.id}.wav")
                val existing = _library.value.song(song.id)
                val chartsOk = loadCharts(song.id)?.version == ChartBuilder.VERSION
                if (wav.exists() && existing != null && chartsOk) continue
                builtinStatus.value = "Preparing built-in songs (${i + 1}/${BuiltinSongs.songs.size})…"
                if (!wav.exists() || wav.length() < 1000) {
                    val pcm = BuiltinSongs.render(song)
                    writeWav(wav, pcm, BuiltinSongs.SAMPLE_RATE, 2)
                }
                saveCharts(song.id, BuiltinSongs.charts(song))
                val entry = Song(
                    id = song.id, title = song.title, artist = "Lanefall Originals", fileName = wav.name,
                    duration = song.duration, bpm = song.bpm, builtin = true, addedAt = i.toLong(),
                    genVersion = ChartBuilder.VERSION,
                )
                edit { lib ->
                    val others = lib.songs.filterNot { it.id == song.id }
                    val builtins = others.filter { it.builtin } + entry
                    lib.copy(songs = builtins.sortedBy { it.addedAt } + others.filterNot { it.builtin })
                }
            }
            builtinStatus.value = null
        }
    }

    /**
     * Rebuilds, one at a time, the levels of imported songs that an older level
     * generator made. A song that can't be rebuilt keeps its old levels; its
     * card's Rebuild levels button tries again.
     */
    suspend fun updateOldLevels() {
        val old = _library.value.songs.filter { !it.builtin && it.genVersion < ChartBuilder.VERSION && audioFile(it).exists() }
        try {
            for ((i, s) in old.withIndex()) {
                builtinStatus.value = "Updating levels to the new difficulty rules (${i + 1}/${old.size})…"
                if (!regenerate(s.id)) {
                    edit { lib -> lib.copy(songs = lib.songs.map { if (it.id == s.id) it.copy(genVersion = ChartBuilder.VERSION) else it }) }
                }
            }
        } finally {
            if (old.isNotEmpty()) builtinStatus.value = null
        }
    }

    private fun writeWav(file: File, pcm: ShortArray, rate: Int, channels: Int) {
        val tmp = File(file.parentFile, file.name + ".tmp")
        RandomAccessFile(tmp, "rw").use { f ->
            f.setLength(0)
            val dataBytes = pcm.size * 2
            val header = java.nio.ByteBuffer.allocate(44).order(java.nio.ByteOrder.LITTLE_ENDIAN)
            header.put("RIFF".toByteArray()).putInt(36 + dataBytes).put("WAVE".toByteArray())
            header.put("fmt ".toByteArray()).putInt(16).putShort(1).putShort(channels.toShort())
            header.putInt(rate).putInt(rate * channels * 2).putShort((channels * 2).toShort()).putShort(16)
            header.put("data".toByteArray()).putInt(dataBytes)
            f.write(header.array())
            val bb = java.nio.ByteBuffer.allocate(64 * 1024).order(java.nio.ByteOrder.LITTLE_ENDIAN)
            var i = 0
            while (i < pcm.size) {
                bb.clear()
                while (bb.remaining() >= 2 && i < pcm.size) bb.putShort(pcm[i++])
                f.write(bb.array(), 0, bb.position())
            }
        }
        if (!tmp.renameTo(file)) throw IOException("Could not save ${file.name}")
    }

    // ------------------------------------------------------------ import

    private fun updateJob(id: String, f: (ImportJob) -> ImportJob) =
        _imports.update { list -> list.map { if (it.id == id) f(it) else it } }

    fun clearFinishedImports() = _imports.update { list -> list.filterNot { it.done } }

    fun displayName(uri: Uri): String {
        var name: String? = null
        try {
            ctx.contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use { c ->
                if (c.moveToFirst()) name = c.getString(0)
            }
        } catch (_: Exception) {}
        return name ?: uri.lastPathSegment ?: "audio"
    }

    /**
     * Copies an audio file into the app, analyses it and builds levels for all
     * four difficulties. Title and artist come from the file's tags unless given.
     */
    suspend fun importAudio(uri: Uri, title: String? = null, artist: String? = null): Song? {
        val jobId = UUID.randomUUID().toString()
        val name = displayName(uri)
        _imports.update { it + ImportJob(jobId, name) }
        return withContext(Dispatchers.Default) {
            genMutex.withLock {
                val ext = name.substringAfterLast('.', "").lowercase().takeIf { it.length in 2..5 } ?: "audio"
                val id = "song-" + UUID.randomUUID().toString().take(12)
                val dest = File(songsDir, "$id.$ext")
                try {
                    updateJob(jobId) { ImportJob(it.id, it.name, 0f, "Copying") }
                    withContext(Dispatchers.IO) {
                        val input = ctx.contentResolver.openInputStream(uri) ?: throw IOException("Could not open the file")
                        input.use { inp -> FileOutputStream(dest).use { out -> inp.copyTo(out, 256 * 1024) } }
                    }
                    val (tagTitle, tagArtist) = readTags(dest)
                    val (fileArtist, fileTitle) = splitFileName(name.substringBeforeLast('.'))
                    updateJob(jobId) { ImportJob(it.id, it.name, 0.05f, "Decoding") }
                    val (mono, seconds) = DecoderStream.decodeForAnalysis(dest.path) { p ->
                        updateJob(jobId) { ImportJob(it.id, it.name, 0.05f + 0.55f * p, "Decoding") }
                    }
                    if (seconds < 5) throw IOException("The song is too short (under 5 seconds)")
                    updateJob(jobId) { ImportJob(it.id, it.name, 0.6f, "Finding beats and melody") }
                    val analysis = AudioAnalyzer.analyze(mono) { p ->
                        updateJob(jobId) { ImportJob(it.id, it.name, 0.6f + 0.35f * p, "Finding beats and melody") }
                    }
                    updateJob(jobId) { ImportJob(it.id, it.name, 0.96f, "Building levels") }
                    val grid = BeatGrid(analysis.beats, 60.0 / analysis.bpm, analysis.downbeatPhase)
                    val set = ChartBuilder.buildAll(analysis.events, grid, analysis.bpm, seconds, analysis::energyAt, id.hashCode().toLong())
                    saveCharts(id, set)
                    val song = Song(
                        id = id,
                        title = title?.takeIf { it.isNotBlank() } ?: tagTitle ?: fileTitle,
                        artist = artist?.takeIf { it.isNotBlank() } ?: tagArtist ?: fileArtist,
                        fileName = dest.name,
                        duration = seconds,
                        bpm = analysis.bpm,
                        addedAt = System.currentTimeMillis(),
                        genVersion = ChartBuilder.VERSION,
                        originalName = name,
                        source = uri.toString(),
                    )
                    edit { it.copy(songs = it.songs + song) }
                    updateJob(jobId) { ImportJob(it.id, it.name, 1f, "Ready", done = true, songId = id) }
                    song
                } catch (e: Throwable) {
                    Log.e(TAG, "import failed: $name", e)
                    dest.delete()
                    File(chartsDir, "$id.json").delete()
                    val msg = when (e) {
                        is OutOfMemoryError -> "Not enough memory to analyse this song"
                        else -> e.message?.takeIf { it.isNotBlank() } ?: "Could not read this file"
                    }
                    updateJob(jobId) { ImportJob(it.id, it.name, 0f, "Failed", error = msg, done = true) }
                    null
                }
            }
        }
    }

    /**
     * Imports the phone files matched to a Spotify list (reusing songs already in
     * Lanefall) and optionally makes a playlist in the Spotify order.
     */
    fun importSpotify(items: List<Pair<SpotifyTrack, LocalAudio>>, playlistName: String?, onDone: (Int) -> Unit) {
        scope.launch {
            val ids = ArrayList<String>()
            for ((t, a) in items) {
                val existing = a.librarySongId ?: _library.value.songs.firstOrNull { it.source.isNotEmpty() && it.source == a.uri }?.id
                val id = existing ?: a.uri?.let { importAudio(Uri.parse(it), t.title, t.artistLine)?.id }
                if (id != null) ids.add(id)
            }
            if (playlistName != null && ids.isNotEmpty()) {
                val pid = "pl-" + UUID.randomUUID().toString().take(10)
                edit { lib -> LibraryOps.addSongs(LibraryOps.createPlaylist(lib, pid, playlistName), pid, ids) }
            }
            onDone(ids.size)
        }
    }

    /** Re-analyses a song (e.g. after the generator improves). */
    suspend fun regenerate(songId: String): Boolean = withContext(Dispatchers.Default) {
        val song = _library.value.song(songId) ?: return@withContext false
        if (song.builtin) {
            val b = BuiltinSongs.byId(songId) ?: return@withContext false
            saveCharts(songId, BuiltinSongs.charts(b))
            return@withContext true
        }
        genMutex.withLock {
            try {
                val (mono, seconds) = DecoderStream.decodeForAnalysis(audioFile(song).path) {}
                val a = AudioAnalyzer.analyze(mono)
                val grid = BeatGrid(a.beats, 60.0 / a.bpm, a.downbeatPhase)
                saveCharts(songId, ChartBuilder.buildAll(a.events, grid, a.bpm, seconds, a::energyAt, songId.hashCode().toLong()))
                edit { lib -> lib.copy(songs = lib.songs.map { if (it.id == songId) it.copy(bpm = a.bpm, genVersion = ChartBuilder.VERSION) else it }) }
                true
            } catch (e: Exception) {
                Log.e(TAG, "regenerate", e)
                false
            }
        }
    }

    private fun readTags(file: File): Pair<String?, String?> {
        val r = MediaMetadataRetriever()
        return try {
            r.setDataSource(file.path)
            val t = r.extractMetadata(MediaMetadataRetriever.METADATA_KEY_TITLE)?.trim()?.takeIf { it.isNotEmpty() }
            val a = r.extractMetadata(MediaMetadataRetriever.METADATA_KEY_ARTIST)?.trim()?.takeIf { it.isNotEmpty() }
            t to a
        } catch (_: Exception) {
            null to null
        } finally {
            try { r.release() } catch (_: Exception) {}
        }
    }

    companion object {
        private const val TAG = "Lanefall"

        /** "Artist - Title" file names; otherwise the whole name is the title. */
        fun splitFileName(base: String): Pair<String, String> {
            val clean = base.replace('_', ' ').trim()
            val parts = clean.split(" - ", limit = 2)
            return if (parts.size == 2 && parts[0].isNotBlank() && parts[1].isNotBlank()) {
                parts[0].trim() to parts[1].trim()
            } else "" to clean
        }
    }
}
