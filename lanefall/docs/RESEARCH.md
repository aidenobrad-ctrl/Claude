# Research notes and test record

## How Magic Tiles 3 plays (research summary)

There's no official rules page: Amanotes only points players to the in-game FAQ. Everything below comes from fan guides and third-party listings, and some of them disagree. Where they conflict, it says so.

### Tile types

| Tile | How you play it | Confidence |
|---|---|---|
| Normal (short, black) tap tile | Tap once before it leaves the screen | All sources agree |
| Long (hold) tile, often blue | Press and hold until the tile ends | All agree |
| Double tiles | Two tiles side by side at the same moment; tap or hold both with two fingers | Several sources |
| Slide tile | A chain of connected tiles; swipe across them in one gesture, following the arrow | One guide plus one listing |
| "Colorless dot" or bonus marker | Mentioned once, never explained | Unverified; not implemented |

### Speed

- Tile speed follows the song's tempo.
- After 3 stars the song loops in "Endless" mode and each round is faster. More rounds earn crowns (up to 3).
- One mod-APK page claims 2× speed after 3 stars and 3× after crowns; a guide contradicts it.

### Scoring

- Taps are judged by how close to the line you hit: Perfect, then Great or Good (one site says "Cool").
- One guide gives the windows as about ±50 ms, ±100 ms and ±150 ms. That's unverified.
- Long tiles score while held.
- Stars come from progress through the song (3 stars), then crowns from Endless rounds.

### Fail rules

- Tapping white or empty space ends the song.
- Letting a tile pass the bottom ends the song.
- Releasing a long tile early: one source says it breaks your combo, another says it costs nothing.

### Revive

- After a fail you can continue from just before the mistake.
- The real game charges ads or gems for this (VIP gets free revives). Lanefall has no ads or purchases, and you set the revive limit.

Sources: [wackysteps guide](https://wackysteps.com/magic-tiles-3/), [magictiles-org guide](https://magictiles-org.pages.dev/blog/how-do-you-play-magic-tiles-3), [magic-tiles-3.io how-to](https://magic-tiles-3.io/how-to-play-magic-tiles-3/), [magic-tiles-3.io tips](https://magic-tiles-3.io/magic-tiles-3-tips-and-tricks/), [Medium review](https://hamsiripanichgon.medium.com/piano-tiles-3-d5987f504927), [WOW88 guide](https://www.wow88.com.my/magic-tiles-3-online/), [GamesGames page](https://www.gamesgames.com/game/magic-tiles-3), [App Store listing](https://apps.apple.com/us/app/magic-tiles-3-piano-game/id1443446174), [Google Play listing](https://play.google.com/store/apps/details?id=com.youmusic.magictiles&hl=en_US).

## Rules Lanefall uses

| Rule | Lanefall |
|---|---|
| Tile types | Tap, long, double (including double-long), slide |
| Judging | Perfect ≤ 50 ms early/late (3 points), Great ≤ 100 ms (2), Good up to 150 ms (1) |
| Long tiles | 1 point per beat held plus a bonus for holding to the end. Releasing early costs points but doesn't fail |
| Slide tiles | Missing the first segment fails. Missing a later segment only breaks the combo |
| Fails | A tile passing the line more than 150 ms late; with Strict taps on, a tap on an empty lane. Taps within 120 ms of a hit in the same or an adjacent lane, or on a lane you're holding, are forgiven |
| Stars and crowns | Stars at ⅓, ⅔ and the end of the song. With Endless rounds on, each further round is 12% faster and adds a crown, up to 3 |
| Speed | Fall time per difficulty (Easy 2.05 s, Normal 1.65 s, Hard 1.18 s, Expert 0.88 s from top to line), adjusted slightly for tempo, times the Scroll speed setting |
| Difficulty | Since 1.0.2, harder levels are faster rather than busier. Hard and Expert are capped at Normal's tile count in every 8-beat stretch (doubles and filler beats count). Within that cap they keep the strongest, most tuneful notes at their real timing (sixteenths and triplets) and leave out weak off-beat ticks. Tiles in one lane never overlap on screen at the level's speed |
| Revive | Rewinds to 2 s before the mistake. A 3-2-1 countdown plays over the music leading up to that point, then the tiles move again. Limit: 0, 1, 2, 3, 5, 10 or unlimited |

## Testing and known limitations

### What was tested, and how

| Stage | Test | Result |
|---|---|---|
| 1. Tiles | JVM tests of the rules engine: judging windows, holds, doubles, slides, empty-lane taps, revive, pause, endless rounds | Pass |
| 1. Tiles | All three built-in songs on every difficulty, played perfectly through the engine by a simulated player | Pass, no false misses |
| 1. Tiles | On an Android emulator (release build): start tile, falling tiles, a missed tile, the "Missed!" panel, Revive with the 3-2-1 countdown, End run, results screen | Works |
| 2. Import | JVM tests of the analyser on click tracks at 90, 120 and 145 BPM, and on the built-in songs | Tempo within 0.15 BPM; onsets within 1 ms; 91 of 91 melody notes found |
| 2. Import | On the emulator (`ImportFormatsTest`, debug build): a short beat saved as WAV, MP3, OGG Vorbis, M4A AAC and FLAC, decoded with Android's own decoders through the app's real code | **OGG:** full import passed (8.00 s, 120.01 BPM; Easy 12, Normal 24, Hard 31, Expert 31 tiles, identical to the desktop result); seeking passed. **M4A:** seeking and full decode passed. **WAV, MP3, FLAC:** not reached; the emulator was shut down before those checks ran |
| 3. Playlists | JVM tests: create, rename, reorder, add (no duplicates), remove, shuffle, delete, and scores keyed per difficulty | Pass |
| 4. Spotify | JVM tests that parse saved Spotify embed pages (track, album, playlist) plus fuzzy-matching tests | Pass |
| 4. Spotify | Live test against open.spotify.com (`SpotifyLiveTest`): a track, a 14-track album and a 50-track playlist | Pass: titles, artists and lengths all read |
| 1.0.1–1.0.3 | On the emulator, release build: the Songs screen with the new gradient look | Works. Found and fixed in 1.0.3: song titles were dark on the purple cards |
| 1.0.1–1.0.3 | On the emulator (`BoardSnapshotTest`): the real renderer drawing Glasswing on Expert through Android's graphics into image files: START tile, mid-song frames with a double, the score, stars and the backdrop changing colour | Works |
| 1.0.1–1.0.3 | JVM (`RendererSmokeTest`): every frame of every built-in song on every difficulty, cleared and failed runs | No errors |
| 1.0.3 | On the emulator (`AudioPlaybackDeviceTest`, debug build): each format played through the game's own music player, the decoder-to-speaker path that failed in 1.0.0 | Pass, in two runs: WAV (22.05 kHz mono), MP3, OGG, M4A (44.1 kHz) and FLAC (48 kHz) all started with no error, reached the audio device, and the song clock matched the device's position within 0.4 s |

### Fixed in 1.0.1: "Invalid audio buffer size"

Version 1.0.0 couldn't play any song, built-in ones included, on many phones. It asked Android for an audio buffer of an eighth of a second, which at 44.1 kHz is 22,050 bytes. Audio is sent in 4-byte frames (16-bit stereo), and 22,050 isn't a whole number of frames, so Android refused the request with "Invalid audio buffer size." The emulator used for testing reports a large minimum buffer, so it never asked for that size and the bug didn't show.

1.0.1 rounds the buffer up to whole frames. If a phone still refuses, it retries at the phone's own minimum size, and only then shows an error that names the sample rate. Tests: `AudioBufferTest` (JVM) checks the size for every common sample rate and device minimum. `AudioBufferDeviceTest` ran on the emulator: Android refused the old 22,050-byte buffer with exactly "Invalid audio buffer size." and opened the new size at every rate from 8 to 96 kHz, including for small device minimums like the user's phone may report.

### Changed in 1.0.2: harder levels are faster, not busier

Before 1.0.2, Hard and Expert added tiles: on the built-in songs run through the import pipeline, Expert had up to 3.4× Normal's tiles (259 v 76 on Night Circuit), and most of the extra ones followed hi-hats, not the tune. `MusicSyncTest` now measures every level against the written score:

| Song (analysed audio) | Tiles Normal / Hard / Expert, before | After | Rows on the melody or a beat, Expert before → after |
|---|---|---|---|
| Glasswing | 91 / 161 / 158 | 93 / 93 / 90 | 63% → 91% |
| Night Circuit | 76 / 161 / 259 | 76 / 76 / 75 | 42% → 100% |
| Paper Lanterns | 90 / 125 / 126 | 90 / 90 / 88 | 54% → 61% (the rest sit on its off-beat piano chords) |

Fall times for Hard and Expert went from 1.32 s and 1.06 s to 1.18 s and 0.88 s.

### Not verified, or limited

- **Frame rate and latency.** The only test device was a software-emulated Android phone with no GPU or hardware acceleration, so it couldn't show whether the game reaches 60+ fps or how low the touch-to-sound latency is on real hardware. The game is built for both: a dedicated render thread synced to vsync, no allocations per frame, hardware touch timestamps and the audio hardware clock. It still needs to be checked on a real phone. If taps feel early or late, use **Settings → Calibrate by tapping**.
- **Audio decoding on a device.** On the overloaded emulator, Android's OGG decoder once failed mid-file (its internal buffer pool timed out). The decoder now restarts the codec and carries on from where it stopped, up to 3 times. The rerun with that fix passed, but the recovery path itself never had to trigger. In the 1.0.3 round, all five formats played through the game's music player on the emulator (see the table). A full import of WAV, MP3 and FLAC (decode plus level building) still hasn't run on a device; it uses the same decoder code as OGG and M4A, which passed.
- **Screen glitch on the emulator.** After leaving a song, the emulator's whole display, home screen included, went black and stayed black; window transitions had stalled there. It happened again in the 1.0.2 round when opening a song: the game was running and drawing 5–8 frames a second, but the screen showed black and the Home key did nothing. On this emulator all graphics run in software on one CPU core, and the game's full-screen frames take about half of it, which starves the system's window animations. On a phone the GPU does that work. It still hasn't been checked on a real phone. Because of it, the Playlists, Settings and Spotify tabs weren't opened on the emulator (their logic is covered by the JVM tests). The 1.0.2 game board was checked by drawing frames into image files instead (`BoardSnapshotTest`). Long tiles, slides and the "Missed!" panel in the new style weren't captured: drawing in software takes about 20 s a frame there.
- **Emulator audio speed.** The emulator's audio device plays slower than real time: in a diagnostic run, plain silence held in memory played at about 27% of real speed at 22.05 kHz and 40% at 44.1 kHz. The game's song clock follows what the audio device has actually played, as it should, so `AudioPlaybackDeviceTest` checks that sound reaches the device and that the clock follows it, not how fast it runs. Tapping START in a song and hearing it wasn't checked on screen because of the display glitch above. The game uses the same music player that test covers.
- **Emulator stability.** The software emulator's system process crashed several times during testing ("Lost network stack", from overload). None of the crashes came from the app.
- **Hit timing on the emulator.** The emulator can't inject taps at musical timing, so actual hits were tested in the JVM engine tests, not on a phone screen.
- **Spotify playlists over 100 songs.** The public embed page that Lanefall reads lists at most 100 tracks, so longer playlists import only their first 100. Private playlists can't be read.
- **`spotify.link` short links.** These are supported in the code but weren't tested against the live service. If one fails, open it in a browser and copy the full `open.spotify.com` link instead.
- **"Find on my phone" and the file picker.** On the test emulator, shared storage wouldn't mount (its media service timed out under software emulation), so these two features were only tested through code, not on a device.
- **First launch.** Creating the built-in songs takes about 5 s of CPU on a desktop and an estimated 10–30 s on a phone. The software emulator hadn't finished after 20 minutes, so for the emulator tests the same code rendered the songs on a desktop and they were copied into the app's storage.
- **Generated levels.** They follow the beat and the loudest pitch. Songs with no clear beat (ambient music, free-tempo classical) produce weaker levels. **Rebuild levels** reruns the analysis but gives the same result unless the generator changes.
- **Signing key.** The release APK is signed with a key that isn't stored in this repository. A future build signed with a different key can't install over this one: uninstall first, which deletes saved scores and imported songs.
