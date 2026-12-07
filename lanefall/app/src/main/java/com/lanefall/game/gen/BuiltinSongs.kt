package com.lanefall.game.gen

import com.lanefall.game.core.ChartSet

/**
 * Three original songs written for Lanefall. Each is described as a melody,
 * a chord per bar and a drum pattern; [render] synthesizes the audio and
 * [charts] builds the levels straight from the written notes.
 */
object BuiltinSongs {
    const val SAMPLE_RATE = 44100

    class Note(val beat: Double, val len: Double, val midi: Int)

    class Song(
        val id: String,
        val title: String,
        val bpm: Double,
        val introBars: Int,
        val melody: String,
        val chords: String,
        /** Drum steps per bar (16 sixteenths): k kick, s snare, h hat, o open hat, x kick+hat, c snare+hat. */
        val drums: List<String>,
        val style: Int,
    ) {
        val beatLen get() = 60.0 / bpm
        val notes: List<Note> by lazy { parseMelody(melody, introBars * 4.0) }
        val chordList: List<String> by lazy { chords.trim().split(Regex("\\s+")) }
        val totalBeats: Double get() = (introBars + chordList.size) * 4.0
        val duration: Double get() = totalBeats * beatLen + 2.5
    }

    val songs: List<Song> = listOf(
        Song(
            id = "builtin-glasswing",
            title = "Glasswing",
            bpm = 100.0,
            introBars = 2,
            melody = """
                E5:1 G5:.5 E5:.5 D5:1 C5:1 | D5:1 G4:.5 B4:.5 D5:1.5 r:.5 | C5:.5 D5:.5 E5:.5 G5:.5 A5:1 G5:1 | F5:1 E5:.5 D5:.5 C5:2 |
                E5:.5 E5:.5 G5:1 C6:1 B5:.5 A5:.5 | G5:1.5 D5:.5 B4:2 | A4:.5 B4:.5 C5:.5 D5:.5 E5:.5 F5:.5 G5:1 | A5:1 G5:.5 F5:.5 E5:2 |
                C6:.5 B5:.5 A5:.5 G5:.5 E5:1 G5:1 | D5:1 B4:1 D5:.5 G5:1.5 | E5:1 A5:1 G5:.5 E5:.5 C5:1 | D5:.5 E5:.5 F5:1 A5:2 |
                G5:1 E5:.5 G5:.5 C6:2 | B5:.5 A5:.5 G5:.5 F5:.5 D5:2 | C5:.5 E5:.5 A5:1 G5:.5 E5:.5 D5:1 | C5:4
            """,
            chords = "C G Am F C G Am F C G Am F C G Am C",
            drums = listOf("x.h.s.h.x.h.s.h.", "x.h.s.h.x.hxs.h."),
            style = 0,
        ),
        Song(
            id = "builtin-night-circuit",
            title = "Night Circuit",
            bpm = 128.0,
            introBars = 2,
            melody = """
                A4:.5 C5:.5 E5:.5 A5:.5 G5:.75 E5:.25 C5:1 | F5:.5 E5:.5 C5:.5 A4:.5 C5:1 r:1 | E5:.25 F5:.25 G5:.5 C6:1 B5:.5 G5:.5 E5:1 | D5:.5 G5:.5 B5:.5 D6:.5 B5:2 |
                A5:.5 A5:.5 G5:.5 E5:.5 A5:1 C6:1 | A5:.5 G5:.5 F5:.5 E5:.5 D5:.5 C5:.5 A4:1 | G4:.5 C5:.5 E5:.5 G5:.5 C6:1 G5:1 | B5:1 A5:.5 G5:.5 D5:2 |
                E5:.25 E5:.25 A5:.5 E5:.25 E5:.25 C6:.5 B5:.5 A5:.5 G5:1 | F5:1.5 A5:.5 C6:2 | C6:.5 B5:.5 G5:.5 E5:.5 G5:1 C5:1 | D5:.5 E5:.5 G5:.5 B5:.5 D6:2 |
                C6:.5 B5:.5 A5:1 E5:1 A5:1 | F5:.5 G5:.5 A5:.5 C6:.5 A5:2 | G5:.5 E5:.5 C5:.5 E5:.5 G5:.5 C6:.5 E6:1 | D6:2 B5:1 G5:1 | A5:4
            """,
            chords = "Am F C G Am F C G Am F C G Am F C G Am",
            drums = listOf("xhhhchhhxhhhchhh", "xhhhchhhxhhhchho"),
            style = 1,
        ),
        Song(
            id = "builtin-paper-lanterns",
            title = "Paper Lanterns",
            bpm = 84.0,
            introBars = 1,
            melody = """
                A4:1 C5:1 F5:2 | E5:1 D5:1 A4:2 | D5:1 F5:1 Bb5:1.5 A5:.5 | G5:3 r:1 |
                A5:1 G5:.5 F5:.5 C5:2 | D5:.5 E5:.5 F5:.5 A5:.5 D6:2 | C6:1 Bb5:1 F5:1 D5:1 | E5:1 G5:1 C6:2 |
                F5:.5 G5:.5 A5:.5 C6:.5 A5:2 | F5:1 E5:.5 D5:.5 A5:2 | Bb5:1 A5:.5 G5:.5 F5:1 D5:1 | E5:2 F5:2 | F5:4
            """,
            chords = "F Dm Bb C F Dm Bb C F Dm Bb C F",
            drums = listOf("k.h.h.h.s.h.h.h.", "k.h.h.h.s.h.h.hk"),
            style = 2,
        ),
    )

    fun byId(id: String) = songs.firstOrNull { it.id == id }

    private val NOTE_BASE = mapOf('C' to 0, 'D' to 2, 'E' to 4, 'F' to 5, 'G' to 7, 'A' to 9, 'B' to 11)

    fun parsePitch(s: String): Int {
        var i = 0
        var pc = NOTE_BASE[s[i++].uppercaseChar()] ?: error("bad pitch $s")
        while (i < s.length && (s[i] == '#' || s[i] == 'b')) {
            pc += if (s[i] == '#') 1 else -1
            i++
        }
        val octave = s.substring(i).toInt()
        return (octave + 1) * 12 + pc
    }

    fun parseMelody(text: String, startBeat: Double): List<Note> {
        val out = ArrayList<Note>()
        var beat = startBeat
        for (tok in text.split(Regex("\\s+"))) {
            if (tok.isBlank() || tok == "|") continue
            val (p, l) = tok.split(":")
            val len = l.toDouble()
            if (p != "r") out.add(Note(beat, len, parsePitch(p)))
            beat += len
        }
        return out
    }

    /** Root and triad (MIDI) for a chord symbol such as "Am", "Bb" or "C". */
    fun chordTones(sym: String): IntArray {
        val minor = sym.endsWith("m")
        val rootName = if (minor) sym.dropLast(1) else sym
        val root = parsePitch(rootName + "3")
        return intArrayOf(root, root + 12, root + 12 + (if (minor) 3 else 4), root + 19)
    }

    /** Synthesizes the song: interleaved stereo 16-bit PCM at [SAMPLE_RATE]. */
    fun render(song: Song): ShortArray {
        val syn = Synth(SAMPLE_RATE, song.duration)
        val bl = song.beatLen
        // Chords and bass.
        for ((bar, sym) in song.chordList.withIndex()) {
            val b0 = (song.introBars + bar) * 4.0
            val t0 = b0 * bl
            val tones = chordTones(sym)
            when (song.style) {
                0 -> {
                    for (k in 1..3) syn.pad(t0, 4 * bl, tones[k].toDouble(), 0.9f, (k - 2) * 0.35f)
                    for (q in 0 until 4) syn.bass(t0 + q * bl, bl * 0.9, tones[0].toDouble(), if (q % 2 == 0) 1f else 0.7f)
                }
                1 -> {
                    for (k in 1..3) syn.pad(t0, 4 * bl, tones[k].toDouble(), 0.6f, (k - 2) * 0.4f)
                    val arp = intArrayOf(tones[1], tones[2], tones[3], tones[2] + 12)
                    for (s in 0 until 16) {
                        syn.pluck(t0 + s * bl / 4, bl / 4, arp[s % 4].toDouble(), if (s % 4 == 0) 0.55f else 0.35f, if (s % 2 == 0) -0.4f else 0.4f)
                    }
                    for (e in 0 until 8) syn.bass(t0 + e * bl / 2, bl * 0.45, (tones[0] - 12 + if (e % 2 == 1) 12 else 0).toDouble(), 0.9f)
                }
                else -> {
                    for (k in 1..3) syn.pad(t0, 4 * bl, tones[k].toDouble(), 1.0f, (k - 2) * 0.3f)
                    syn.bass(t0, 2 * bl, tones[0].toDouble(), 0.9f)
                    syn.bass(t0 + 2 * bl, 2 * bl, (tones[0] + 7).toDouble(), 0.7f)
                    for (q in 0 until 4) syn.keys(t0 + q * bl + bl / 2, bl / 2, tones[2 + q % 2].toDouble(), 0.25f, 0.5f, 0.4f, 0f)
                }
            }
        }
        // Drums: from the second intro bar onward.
        val barsTotal = song.introBars + song.chordList.size
        for (bar in 1 until barsTotal) {
            val pat = song.drums[bar % song.drums.size]
            val t0 = bar * 4 * bl
            for (s in 0 until 16) {
                val t = t0 + s * bl / 4
                when (pat[s]) {
                    'k' -> syn.kick(t, 1f)
                    's' -> syn.snare(t, 1f)
                    'h' -> syn.hat(t, if (s % 4 == 0) 0.9f else 0.6f)
                    'o' -> syn.hat(t, 0.8f, open = true)
                    'x' -> { syn.kick(t, 1f); syn.hat(t, 0.8f) }
                    'c' -> { syn.snare(t, 1f); syn.hat(t, 0.6f) }
                }
            }
        }
        // Melody on top.
        for (n in song.notes) {
            syn.keys(n.beat * bl, n.len * bl, n.midi.toDouble(), 0.95f, 0f, 0.3f, if (n.len >= 1.5) 0.5f else 0.3f)
        }
        return syn.finish()
    }

    /** Levels for every difficulty, built from the written melody. */
    fun charts(song: Song): ChartSet {
        val bl = song.beatLen
        val events = ArrayList<MusicEvent>()
        val chordStarts = song.chordList.indices.map { (song.introBars + it) * 4.0 }.toHashSet()
        for (n in song.notes) {
            val onBeat = n.beat % 1.0 == 0.0
            val strength = 0.55 + (if (onBeat) 0.2 else 0.0) + (if (n.len >= 1) 0.1 else 0.0)
            val chord = if (n.beat in chordStarts) 3 else 1
            events.add(MusicEvent(n.beat * bl, strength, n.midi.toDouble(), n.len * bl, chord))
        }
        val beats = DoubleArray(song.totalBeats.toInt() + 1) { it * bl }
        val grid = BeatGrid(beats, bl, 0)
        val introEnd = song.introBars * 4 * bl
        val melodyEnd = (song.notes.maxOfOrNull { it.beat + it.len } ?: song.totalBeats) * bl
        // The fill rule adds beat tiles where there is sound; the intro gets a gentle pulse.
        val energy: (Double) -> Double = { t -> if (t >= bl * 4 * (song.introBars - 1).coerceAtLeast(0) && t <= melodyEnd) 0.6 else 0.0 }
        return ChartBuilder.buildAll(events, grid, song.bpm, melodyEnd + 0.5, energy, song.id.hashCode().toLong())
            .also { require(introEnd >= 0) }
    }
}
