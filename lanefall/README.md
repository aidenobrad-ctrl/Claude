# Lanefall

An offline 4-lane falling-tile rhythm game for Android, written in Kotlin. Lanefall's name, visuals, icon and three built-in songs are all original. Built-in music is synthesized on the phone, so the app ships no audio samples.

- Tap, long (hold), double and slide tiles on 4 lanes
- Import your own MP3, WAV, OGG, M4A or FLAC files. Levels are generated on the phone from the song's beats and melody
- Easy, Normal, Hard and Expert for every song, with a timing offset and a tap-along calibration
- Playlists: create, rename, reorder, delete, shuffle, play all
- Revive after a miss: the song rewinds to about 2 s before the mistake, then counts down from 3. No ads and no purchases; you set the revive limit (0, 1, 2, 3, 5, 10 or unlimited)
- Songs, levels, high scores, playlists and settings are saved on the phone
- Spotify links: paste a song, album or playlist link to read titles and artists, then match them to audio files already on your phone. No Spotify audio is downloaded or recorded. This is the only feature that uses the internet.

## Install on your phone

The ready-made APK is [`release/Lanefall-1.0.4.apk`](release/Lanefall-1.0.4.apk). It needs Android 8.0 or newer and is about 1.5 MB.

1. On your phone, open this download link: <https://github.com/aidenobrad-ctrl/Claude/raw/ccr-f62fe833-hfvq9c/lanefall/release/Lanefall-1.0.4.apk>. Or browse to `lanefall/release/Lanefall-1.0.4.apk` on GitHub and tap **Download raw file**.
2. Open the downloaded file from the notification or from the **Files / Downloads** app.
3. If Android asks, allow your browser or Files app to **Install unknown apps**, then go back and tap **Install**.
4. Open **Lanefall**. The first launch spends a few seconds (10–30 s on most phones) creating the three built-in songs.

Play Protect may warn that it doesn't recognise the developer. That's because the app isn't from the Play Store. Choose **Install anyway** if you're happy to proceed.

Already have an older version? Install this one the same way, over the top: your songs, scores and playlists are kept. Version 1.0.0 couldn't play any song on some phones ("Invalid audio buffer size"); 1.0.1 fixed that. In 1.0.2, Hard and Expert became faster instead of busier; songs you imported earlier get their levels rebuilt in the background the first time you open the app. 1.0.3 fixes song titles that showed in dark text. 1.0.4 makes taps more forgiving, makes dragging through slides worth far more than tapping them, adds vibration and new effects, and gives the whole app a new look.

From a computer with USB debugging turned on: `adb install release/Lanefall-1.0.4.apk`.

## How to play

1. On **Songs**, pick a difficulty at the top and tap a song's ▶ button. Or tap the song itself to open its card, which shows your best score and stars for each difficulty, then tap **Play**.
2. Tap the blue **START** tile to begin.
3. Hit each tile as its bottom edge reaches the line near the bottom of the screen:
   - **Tap tile** (black): tap it once. Tapped tiles turn pale and keep falling.
   - **Long tile** (tall black tile with a blue line and a ring): press the ring and keep holding until its tail passes the line. You score for each beat held, plus a bonus for holding to the end. Letting go early costs points but doesn't end the run.
   - **Double tiles** (two black tiles side by side): hit both together with two fingers.
   - **Slide tile** (black tiles with gold arrows, joined by a trail): touch the first one, then drag your finger across the chain without lifting. A gold trail follows your finger while you drag.
4. Timing is judged against the line: **Perfect** within 50 ms (3 points), **Great** within 100 ms (2 points), **Good** after that (1 point).
5. You don't have to hit the middle of a tile. A tap counts for a tile if it lands on it, up to 40% of a lane's width beside it, or up to half a tile above or below it, and a tile can still be tapped until three quarters of it has passed the line.
6. The run ends if a tile gets further past the line than that, or (with **Strict taps** on) if you tap the middle of an empty lane. Taps right after a hit in the same or the next lane are forgiven. Missing a later tile of a slide only breaks your combo.
7. Stars come at ⅓, ⅔ and the end of the song. With **Endless rounds** on, the song then loops 12% faster each round, and each round adds a crown (up to 3).
8. After a miss, tap **Revive**: the song rewinds to about 2 s before the mistake and counts down 3, 2, 1. Once the song has started, you can pause with the round button at the top left.

### Scoring

| | Points |
|---|---|
| Tap tile, or the first tile of a slide | Perfect 3, Great 2, Good 1 |
| Each further slide tile, reached by dragging | Its judgement (timed generously) **+2** |
| A whole slide in one drag | **+5** more |
| A slide tile tapped on its own instead | 1 (counts as Good) |
| Long tile | Its judgement, +1 per beat held, +2 for holding to the end |

So a four-tile slide is worth 23 points dragged and 6 tapped. If your finger gets ahead of a slide, each tile still waits until its moment, so you still get Perfect.

### Effects and vibration

Each hit sends a shockwave and sparks from the tile and a beam of light up its lane: gold for Perfect, blue for Great. Slides leave a gold trail and show their bonus. Every 25 combo gets a banner; from 50 combo the board takes on a gold glow. The board pulses with the beat. A mistake shakes the screen, and clearing a song sets off confetti.

With **Vibration** on, Perfect hits give a crisp click and other hits a lighter tick. Long tiles pulse while held, a finished slide gives a rising buzz, combo milestones and stars give a double knock, and a mistake gives a heavy thud. On Android 11 and later the phone's richer haptic effects are used where available. On Android 13 and later it follows the phone's media vibration setting.

### Difficulties

Harder levels don't add tiles. Hard and Expert have about as many tiles as Normal in every part of the song. What changes is how fast they fall and how closely they follow the music: on Hard and Expert, tiles land on the melody's real rhythm (quick runs, off-beat notes, triplets), and filler such as hi-hat ticks is left out.

| | Fall time (top to line) | Tiles land on | Extras |
|---|---|---|---|
| Easy | 2.05 s | Beats (fewer tiles) | Long tiles on sustained notes; no slides |
| Normal | 1.65 s | Half beats | Doubles on strong downbeats; short slides |
| Hard | 1.18 s | The melody's own rhythm | Doubles on accents, double-long tiles, slides, tiles under long tiles |
| Expert | 0.88 s | The melody's own rhythm | As Hard, closer together, more long tiles |

Fall times vary a little with the song's tempo.

The **Scroll speed** setting scales every difficulty from 0.7× to 1.6×.

### Settings

- **Timing offset** (−250 to +250 ms): use a positive value if tiles reach the line before you hear the beat, as with Bluetooth headphones. **Calibrate by tapping** plays a click track and sets the offset from your taps.
- **Revives per run**: 0, 1, 2, 3, 5, 10 or unlimited.
- **Strict taps**: if on, a tap in the middle of an empty lane ends the run. Taps just beside a tile always count for it.
- **Endless rounds** (up to 3 crowns), **Scroll speed**, **Vibration**, **Show frame rate**.

## Import your own songs

**Songs → Import audio** opens Android's file picker. You can select several files at once. Each file is copied into the app, then analysed in four steps:

1. **Decoding:** Android's own decoders handle MP3, WAV, OGG (Vorbis/Opus), M4A (AAC/ALAC) and FLAC.
2. **Beat and tempo detection:** the song is downmixed to 22 kHz mono, then the app finds onsets (spectral flux), estimates the tempo (autocorrelation) and tracks the beats (dynamic programming).
3. **Melody:** the strongest pitch at each onset sets which lane a tile falls in, so rising melodies move right. Sustained notes become long tiles.
4. **Levels:** all four levels are built on the beat grid at once, about 1–2 seconds of work per minute of music on a recent phone.

Songs can be up to 12 minutes long. Imported songs keep working if you delete the original file. A song's card also has **Add to playlist**, **Rename**, **Rebuild levels** and **Delete**.

You can also share a Spotify link to Lanefall from the Spotify app's **Share** menu.

## Spotify matching

The **Spotify** tab takes a song, album or playlist link (`open.spotify.com/...`, `spotify:` URI, or a `spotify.link` short link). It reads only the public embed page, which gives titles, artists and durations; it never fetches audio. Then pick one:

- **Find on my phone** asks for permission to read your music files, then searches Android's media library.
- **Pick a folder** searches one folder you choose, with no permission needed.

Each Spotify track is matched by title, artist and length, and you can change or skip any match before you tap **Import**. The matched files go through the normal import, and you can save them as a playlist in Spotify's order.

## Build it yourself

You need JDK 17 or newer and the Android SDK (platform 36, build-tools 36). Then run:

```sh
cd lanefall
./gradlew assembleRelease   # app/build/outputs/apk/release/app-release.apk
./gradlew testDebugUnitTest # 37 offline JVM tests: rules engine, level generator, renderer, playlists, Spotify parsing
./gradlew connectedDebugAndroidTest  # on a phone/emulator: imports WAV/MP3/OGG/M4A/FLAC end to end
LANEFALL_LIVE=1 ./gradlew testDebugUnitTest --tests '*SpotifyLiveTest'  # real Spotify pages
```

Release builds are signed with the key named in `lanefall/keystore.properties` (`storeFile`, `storePassword`, `keyAlias`, `keyPassword`). That file and the key aren't in git. Without them the release build falls back to the debug key.

## How it's built

| Part | Files |
|---|---|
| Rules engine (judging, holds, slides, fails, revive, stars/crowns) | `core/GameEngine.kt`, `core/Chart.kt` |
| Renderer on its own thread, synced to vsync, with no allocations per frame | `game/Renderer.kt`, `game/GameView.kt`, `game/Fingers.kt` |
| Vibration | `game/Haptics.kt` |
| Audio clock (AudioTrack timestamps) and streaming decoder | `audio/AudioPlayer.kt`, `audio/AudioDecoder.kt` |
| Level generator | `gen/AudioAnalyzer.kt`, `gen/ChartBuilder.kt`, `gen/Fft.kt` |
| Built-in songs (synthesized) | `gen/Synth.kt`, `gen/BuiltinSongs.kt` |
| Library, playlists, scores, settings (JSON in app storage) | `data/` |
| Spotify link reading and local matching | `spotify/` |
| Compose screens and the design system (colours, type, glass cards, buttons, song artwork) | `ui/Theme.kt`, `ui/Common.kt`, `ui/`, `MainActivity.kt` |

To keep latency low:
- Touches are read with their hardware timestamps, so a tap is judged by when your finger landed, not when the frame drew.
- The game clock follows the audio hardware's playback position.
- The display is asked for its highest refresh rate (90/120 Hz where available).

## Research notes

Rules were based on public guides to Magic Tiles 3; see [docs/RESEARCH.md](docs/RESEARCH.md).

## Known limitations

See the bottom of [docs/RESEARCH.md](docs/RESEARCH.md#testing-and-known-limitations) for what was and wasn't tested.
