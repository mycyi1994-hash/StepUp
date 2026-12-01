# StepUp interaction, sound and typography

This update applies to the native Android consumer app. The existing Volt/Carbon
identity, artwork, reward rules and repository architecture remain its foundation.

## Experience by module

| Module | Motion and type | Sound / haptics |
| --- | --- | --- |
| Entry and login | Shorter prepared splash, quiet crossfade, restrained speed field | No startup sound |
| Home | Card entrances, smoothly changing metrics and energy, tabular Barlow figures | Controls respond once; opening a run does not announce a started session |
| Run and courses | Readable distance/time, result entrance and bounded celebration, smooth meters | Actual service start/resume, pause, lap and settlement; selection/save after persistence |
| Community and crews | Consistent selection, route transitions, per-digit party countdown | Posted comment/post, crew creation/join, selection, each countdown beat |
| Items and sneaker detail | Production artwork now honors its animation flag; mint reveal and celebration | Mint, equip, upgrade and boost success only after repository success; distinct rejection cue |
| Events | Reward total celebration and animated progress | Successful claim vs unavailable claim |
| Profile, analytics and achievements | Numeric hierarchy, growing charts, card entrances | Goal/avatar changes after persistence |
| Wallet, notifications, settings and support | Shared typography, navigation, controls; FAQ transition | Short control feedback; no invented settlement sounds |

## Controls

Profile → **Sound & motion** controls sound effects, background music, the button
tap sound, haptics and reduced motion separately (effects and music on by default,
tap sound off — 2026-11-26 sound sheet). The settings persist in DataStore and are
localized in English, Korean, Japanese and Chinese. A preview plays the achievement cue.

SoundPool is owned by the Activity composition and plays up to four sounds at
once; each file is already loudness-matched, so the app plays it at 1.0. Background
state, app mute, system touch-sound mute, silent/vibrate mode, Do Not Disturb and
zero system volume suppress audio. If another app is playing music, a sound briefly
ducks it (transient may-duck focus) instead of being skipped. The pup-room music
loops only on the pup screen and fades out over 0.5 s when you leave. The 1 km and
run-warning sounds come from the run service so they play with the screen off.
Existing streams stop on pause/disposal or app mute. Android's haptic setting
controls vibration independently.

System animation scale zero and the in-app reduced-motion option remove screen
travel, number interpolation and decorative loops. Decorative transitions are
not composed while the Activity is paused. Visual and textual outcomes always
remain available without sound or motion. Controls retain disabled and selected
semantics; major custom buttons have a minimum 48 dp height and grow with text.

## Typography and assets

Pretendard 400/500/600/700/800 is bundled for body copy and headings. Barlow
600/700 provides distinct, tabular workout figures. The platform supplies glyphs
outside each font's coverage, including emoji. No font request is made at runtime.
Original font files, upstream commit links and SIL OFL licenses are included in
`app/src/main/assets/licenses/`. Sound effects and the pup-room music come from
the 2026-11-26 sound pack (`design/sound-2026-11-26/` — which sound plays where,
playback rules); the app files are `app/src/main/res/raw/*.ogg`.

## Validation

```sh
python tools/check_experience_assets.py
./gradlew :app:testDebugUnitTest :app:lintDebug :app:assembleDebug :app:assembleRelease :app:assembleDebugAndroidTest
./gradlew :app:connectedDebugAndroidTest
```

`ExperienceUiTest` renders 25 module screens in Korean, English, Japanese and
Chinese, plus eight compact-phone / 160% text captures and six navigation captures.
The dashboard fixture includes 12,840 steps so numeric clipping is visible.
Navigation is exercised with motion enabled; reduced-motion metrics are checked
separately. The tests also verify settings persistence, disabled controls and
Android decoding of every bundled sound.

The **Experience QA** workflow requires all 114 PNGs to be preserved, along with
Android test results, lint reports and the debug APK. Its emulator-only command
keeps the test APK installed until screenshots have been copied; normal app
builds are unaffected. Rendering checks and manual visual review complement
each other; merely producing a PNG does not establish that its layout is correct.

The JVM suite contains 28 tests: existing reward/run-integrity checks, exhaustive
sound policy combinations, and run cue transitions (including quiet timer/step
updates, no repeated receipts, and rejection of invalid-session celebrations).

Release signing still uses the existing external signing configuration described
in `RELEASE-SIGNING.md`. No production signing key is stored in this repository.
