# Store assets: the Pixfin studio

**Temporary working spec** for one tool that makes all of Pixfin's App Store assets: the App Preview videos for iPhone and iPad and the screenshot decks, in all nine locales, from captures of the real app, with nothing recorded by hand. It replaces `tools/screenshots-studio` (a vendored Next.js editor, exported by hand in a browser), `marketing/screenshots/src/compose.mjs` (its port, kept in sync by hand) and `tools/refresh_studio_screenshots.py`, and `fastlane screenshots` drives it. README Part IV points here; where this file and README disagree, this file and the code win. The file is deleted once part 14 is done.

**How to use it.** One part per conversation: start with *"Build part N from STORE_ASSETS_SPEC.md"*. Check the part's **Needs** first and build nothing until they hold. When it is built, set its **Status** to *Built*, add an **As built** note (where things live, and how the calls it left open went), do its **README to fix**, and correct any later part that relied on something this one changed. **Parts run to the end without the user:** nothing waits for a sign-off, a pick or an approval (see the rules). They can be run one at a time, or chained by a conductor conversation that runs each part in a fresh subagent and commits it.

## The work

|   # | Part                                                                  | Needs      | Status      |
| --: | --------------------------------------------------------------------- | ---------- | ----------- |
|   1 | The studio, and one screenshot through it                             | -          | Built       |
|   2 | Capture plumbing, and frames 1 and 2 captured                         | -          | Built       |
|   3 | Frames 1 and 2 designed                                               | 1, 2       | Built       |
|   4 | Frames 3 to 5                                                         | 3          | Built       |
|   5 | Frames 6 and 7                                                        | 3          | Built       |
|   6 | Slow-motion capture mode in the app                                   | -          | Built       |
|   7 | The take recorder                                                     | 1, 6       | Built       |
|   8 | The takes                                                             | 2, 7       | Built       |
|   9 | The previews, silent                                                  | 3, 8       | Built       |
|  10 | The previews' audio slot                                              | 9          | Not started |
|  11 | Nine languages                                                        | 4, 5, 9    | Not started |
|  12 | The iPad deck                                                         | 4, 5       | Not started |
|  13 | One lane: `fastlane screenshots` makes everything, `metadata` uploads | 10, 11, 12 | Not started |
|  14 | Landing pages, retirement, README                                     | 13         | Not started |

Parts 1, 2 and 6 need nothing, so the screenshots (2, 3, then 4, 5 and 12) and the video (6, 7, 8, then 9 and 10) can run side by side.

**Between part 2 and part 13 the old pipeline cannot frame the new captures**: compose.mjs has no captions for the new frames, `metadata` refuses decks that don't match the screenshot suite, and `web_screenshots` stops before committing because the landing pages still name the old frames. Copy still uploads with `fastlane metadata skip_screenshots:true`, and the decks already in App Store Connect and on the site stay up.

## Rules for every part

- **Pixfin-specific.** The studio makes exactly the assets below: no editor, no templates, no other apps, no Android, no mocked UI. A new screenshot or shot is code and data in the repo, previewed in Remotion Studio.
- **No design calls for the user.** The user is not a designer and has given the brief: the converting sets and the App Masters findings (References, below). Every design decision, pick and judgement is made in the part against that brief and these rules: render it, look at it beside the references, and iterate until it holds up. The reasons go in As built.
- **Real captures.** Every pixel inside a phone, and every zoom-out, is a capture of the app. Outside the phone the studio adds only backgrounds (the app's own water), device frames, headlines, captions and the app's own creature art.
- **Read the app, never restate it.** Water colours come from the app's colorsets (`Sources/SharedUI/Resources/Assets.xcassets`, the `Journey.*`, `Theme.*` and `Scene.*` stops), creatures from `Packages/CreatureArt`, sounds from `Sources/AudioServices/Resources/Audio`, frames and takes from what is on disk. No second list of locales, frames or sizes: the Snapfile owns locales and devices, the screenshot suite owns frames, and the studio's device table owns store sizes (fastlane reads it from part 13).
- **Swift side.** Capture tooling is DEBUG-only and takes no tests (say so in the commit); a change to shipped code keeps its tests. Snapshot baselines are never created, moved or deleted. A new file in an Xcode target (`PixfinUITests`, `App`) would need the user to add it in Xcode, which would stop the run, so extend the existing files there; SPM targets take new files freely. Code comments never cite this file or README sections.
- **Runs, unattended.** Parts build the app and run tests, captures and recordings as the work needs, without asking. Rendering the studio is how a design gets judged, so render and look at the result.
- **Nothing fetched or generated.** The device frames are screenshots-studio's own, and the audio is delivered by the user later (part 10).
- **Copy.** Spaced hyphens, never em dashes (CJK `——` and German `–` excepted). The nine languages are written straight into the copy files, then reviewed in a separate pass. Store copy never goes into the app's catalogs.
- **Nothing is committed** unless the user asks; a conductor run asks for one commit per finished part.

## What the studio makes

### The preview video

Accepted on 2026-10-03. **One timeline makes two previews**, the iPhone's and the iPad's, each from its own device's takes, with the same captions and sound. App only: Apple's guideline 2.3.4 allows screen captures of the app with text overlays and narration, so no people, no hands and no device frame. Full-screen captures, hard cuts, Dark appearance (the glow and the bloom read best on dark water, and Freshwater is pale in Light), no logo card, since the store shows the icon beside the video. The first frame is the payoff, and it works muted. The star is **Bubbles, a betta**: the grown betta is the app icon, and its last two stage-ups are the biggest of any fish.

| Time      | On screen                                                                                          | Caption                          |
| --------- | -------------------------------------------------------------------------------------------------- | -------------------------------- |
| 0:00-1.0  | Bubbles nearly grown; the steps count from 35,000 to 40,000 and the bar fills                      | You walked.                      |
| 1.0-2.2   | The bar stops, glow and bubbles, the grown betta; "Day 5 · Mature"                                 | It grew up.                      |
| 2.2-7.2   | "Tank complete!", the celebration glow, "Your betta has fully matured.", 5 days, 40,000 steps      | none: the app says it            |
| 7.2-9.8   | Day 3, back from a walk: the count climbs, the bar stops at 20,000, a stage-up; "Day 3 · Juvenile" | A new stage every few days       |
| 9.8-12.0  | Today's ring closes, "Goal met", the loop-the-loop                                                 | Hit today's goal. It celebrates. |
| 12.0-15.6 | Three other creatures' biggest stage-ups, 1.2 s each, each in its own water                        | 32 creatures to raise            |
| 15.6-19.2 | The Gallery at 12 of 32, scrolling past raised creatures and dimmed ones still to raise            | none                             |
| 19.2-24.0 | Grown Bubbles swimming calmly in the finished tank                                                 | Walk more. Grow a companion.     |

- **Poster frame 0:02.4**, the peak of the completion glow: the bloom's ring round the grown betta, with "Tank complete!" whole above it (`PREVIEW_POSTER_SECONDS` in `src/timeline.ts`). The script had 0:03.5, but in the cut the glow has faded by then, as it has at Apple's default 0:05 (part 9's As built). deliver takes one time code for every preview, which suits one timeline in nine languages.
- **The three creatures** at 12.0-15.6, picked from their sprites in part 8: the poison frog (four-limb tadpole to froglet, over the Amazon's flooded forest), the giant squid (a clear juvenile to the red sub-adult, over the deep sea's descent) and the genji firefly (pupa to the winged adult, in firefly dusk).
- **Left out on purpose:** the widget, the Progress tab and the colour morphs (features, not moments), the paywall (prices) and the plan's dated line (dates).
- **Sound** (part 10): delivered by the user later, as one stereo track timed to this timeline, which serves both previews. The studio makes no audio: it lays the delivered track under the previews, with a silent one until it arrives. The plan as of 2026-10-03, for whoever makes it: the app's own sound effects on each event, over a music bed in four sections that change on the cuts.
  - **Sound effects:** `stage-up.m4a` at 1.0, 8.5, and 0.2 s into each 1.2 s clip (12.2, 13.4 and 14.6); `tank-complete.m4a` at about 2.2, as "Tank complete!" comes in; `reaction-loop.m4a` on the loop, about 10.1. Those are the cut part 9 renders; the studio writes the exact times (part 10).
  - **Hook, 0:00-7.2:** the main melody from the first beat, kalimba and marimba over a soft pad, lifting at the completion.
  - **Walk, 7.2-12.0:** a soft kick on every beat like footsteps, shaker, round bass.
  - **Collection, 12.0-19.2:** brighter and fuller, glockenspiel accents, gently building.
  - **Resolve, 19.2-24.0:** the home chord, a bell fading to silence by 24.0.
  - **Whole track:** instrumental, cozy, warm, hopeful, playful, acoustic, 100 BPM (the app's own 100 steps a minute), major key; no vocals, EDM drops, trap hi-hats, trailer hits or minor keys.
- **Apple's limits:** 886 × 1920 for the 6.1-6.9" iPhones (the `IPHONE_67` set) and 1200 × 1600 for the 13-inch iPad (the `IPAD_PRO_3GEN_129` set), both portrait, 15-30 s, at most 30 fps, H.264 at 10-12 Mbps (or ProRes 422 HQ), stereo AAC at 256 kbps and 44.1 or 48 kHz, under 500 MB, up to three per device size per locale. A preview without an audio track is rejected, so a silent stereo track goes on until the delivered audio is in place. It autoplays muted.

### The screenshots

Planned on 2026-10-03. Search results show the video and screenshots 1 and 2, so those two carry most of the weight: the video shows the payoff, 1 how it works, 2 how much there is to collect. The frame names are what fastlane and the landing pages key on; keep them.

|   # | Frame          | Headline (highlight in bold)              | In the phone                                 | Zoom-out                                                                                              | Background                                   |
| --: | -------------- | ----------------------------------------- | -------------------------------------------- | ----------------------------------------------------------------------------------------------------- | -------------------------------------------- |
|   1 | `01_Walk`      | Every walk / **grows your fish**          | Bubbles' tank: sub-adult, Day 4              | The steps panel: bar, "Day 4 · Sub-adult", today's ring. Bubbles also swims out past the phone's edge | Bubbles' own freshwater, light rays, bubbles |
|   2 | `02_Collect`   | Raise and collect / **32 real creatures** | The Gallery, 12 of 32 collected              | Three tiles popping out: the river dolphin, the river stingray and the guppy                          | The Gallery's Open Water blue                |
|   3 | `03_GrowUp`    | From hatchling / **to fully grown**       | "Tank complete!" for Bubbles                 | The Progress tab's Your companion card: each stage with its date, "Bubbles grew up in 5 days"         | Bubbles' water                               |
|   4 | `04_Plan`      | Walk a little more / **every week**       | The Progress tab, the plan                   | The Goals met card with the week's rings                                                              | Calm teal                                    |
|   5 | `05_NoStreaks` | Miss a day? / **Lose nothing.**           | Onboarding's "Pixfin works differently" page | Its row: "No streaks. Miss a day and lose nothing."                                                   | Firefly Dusk purple                          |
|   6 | `06_Glance`    | Your fish, / **always with you**          | Pixfin's own Home tab: the tank              | The widget and an Apple Watch, both drawn by the app, overlapping the phone as Strava's watch does    | Still Water                                  |
|   7 | `07_Facts`     | Real animals, / **real facts**            | A species page with its photo                | A "Did you know?" fact                                                                                | The Encyclopedia's Kelp Garden green         |

- **Headline only:** two lines, at most six words in English, one phrase highlighted. The small uppercase label goes, since nobody can read it at search size.
- **One zoom-out per screenshot,** cut from a real capture: the same screen, or a second screen captured in the same test (3 and 6). Drawn at or under the capture's own pixel size, so it stays sharp; the phone already draws the screen smaller than that.
- **A bigger phone, in screenshots-studio's frames:** its gold iPhone bezel and its drawn iPad frame, moved into the studio. The phone may run off the bottom edge.
- **Rich water, not pale:** each background is the water of the creature in the phone, drawn by the app itself (part 2).
- **Dark captures,** to match the video.
- **No ratings, awards or user counts** until there are real reviews to quote; a reviews screenshot can then take slot 3. Nothing seasonal.
- **The watch deck stays as it is:** `08_WatchGlance`, the real watch page cut to 422 × 514, uploaded bare.
- **Testing:** at about 25 installs a week, Apple's product page tests would take months, so the set ships as designed. Once traffic allows, test video against no video first, then screenshot 1's headline.

### The nine locales

`en-US`, `de-DE`, `es-ES`, `fr-FR`, `it`, `pt-BR`, `ja`, `zh-Hans`, `zh-Hant`: App Store Connect's codes, as the Snapfile lists them. Everything inside the phone is that locale's own capture, and the headlines and captions come from that locale's copy file. A missing one is an error, never a silent fall back to English.

### References

They are the design brief: the parts make every design call from them and the rules above.

- **The converting sets,** while they exist: `~/Desktop/Strava` (9 screenshots and a recording of its preview), `~/Desktop/Brainrot`, `~/Desktop/Cal AI`. Cal AI's `IMG_0634.PNG` is the zoom-out reference. Strava's first screenshot is frame 6's: its own Home tab in the phone, its watch overlapping it. None of Strava's nine shows the iOS Home Screen.
- **The App Masters talk** (YouTube `4RpS1BMJEaw`, its first 5:12): the first three assets show in search; a themed background beat a plain one (+10-13%); feature close-ups enlarged beyond the phone made the biggest jump (+45%); faces in the first three lift conversion, and without people the creature is the face; seasonal screenshots lost; test one thing at a time; video sometimes hurts non-games.

## How the studio is built (decided)

- **Remotion, in `marketing/studio/`.** React rendered by headless Chrome to PNG stills and MP4. One engine for stills and video; `OffthreadVideo` embeds real takes frame-accurately; Chrome does the CJK font fallback and colour emoji that made compose.mjs use it; and Remotion Studio previews every asset live with its props, which replaces the Next.js editor. Tracked: sources, `package.json`, the lockfile. Ignored: `node_modules`, the staging folders (`.stage/`), renders. The licence is free for companies of up to three people, which RJ Labs is.
- **Not appshot.** `~/Desktop/appshot-main` (a Remotion template) mocks the app's UI in JSX, which Pixfin can't use. At most borrow a primitive or two and its render flags (`--codec h264 --crf 18 --pixel-format yuv420p --color-space bt709`).
- **Only what these assets need:** a device frame with a capture in it, a two-line headline with a highlight, a zoom-out (a region of a capture, enlarged, masked, shadowed), a creature sprite breaking the frame (frame 1), the app's water behind it all, and a preview timeline cut on marks with captions and a slot for the delivered audio. Nothing else.
- **Device frames:** screenshots-studio's own, moved in from compose.mjs, which ports them: the iPhone's gold bezel (`mockup.png`, now `marketing/studio/src/devices/iphone-bezel.png`, 1022 × 2082, with its measured screen opening, `PHONE_SCREEN`) and the iPad frame it draws in code (a dark rounded body, 770 × 1000, the screen inset 4% across and 2.8% down). No other frames, and nothing downloaded.
- **Inputs:** stills from `fastlane screenshots` (`fastlane/screenshots/<locale>/<deck>/NN_Name.png`, with its regions file `NN_Name.json` beside it and any second screens in `NN_Name/`), the water behind each screenshot (`fastlane/water/<deck>/NN_Name.png`, one a device, not a locale), all from part 2, and takes from the recorder (`fastlane/takes/<locale>/<deck>/<take>.mp4` with their marks beside them in `<take>.json`, part 7). Both are regenerable and stay ignored.
- **Outputs:** `marketing/screenshots/<locale>/{iPhone,iPad,watch}/NN_Name.png`, the paths `metadata` already stages from, and `marketing/previews/<locale>/IPHONE_67-01_Preview.mp4` and `IPAD_PRO_3GEN_129-01_Preview.mp4` (deliver picks each preview's set from that token in its filename); both regenerable and ignored. Until part 13 switches them over, the studio renders into its own ignored `marketing/studio/out/` (the previews under `out/previews/<locale>/`), so the live pipeline keeps working.
- **Copy:** `marketing/studio/copy/<locale>.json`, each screenshot's headline with its highlight marked, and each preview caption with its line break and highlight marked the same way. A caption that repeats the app's own words may quote the app's string by key, so it stays word for word what the app says (*"Walk more. Grow a companion."* is the tour's first headline).
- **One command line,** with the selectors the lanes already use: locales, devices, frames, and the preview.

## Part 1. The studio, and one screenshot through it

- **Status:** Built.
- **Needs:** nothing.
- **Job:** stand up `marketing/studio/` and render screenshot 1 for en-US iPhone, with today's `01_Hero` capture standing in for the new one, so every later part plugs into a working engine.
- **Build:**
  - The Remotion project with pinned versions, `npm run studio` for the live preview, and a CLI that bundles once and renders every still with one shared browser, several at a time.
  - How captures reach the bundle. Remotion serves files over HTTP, so `file://` paths won't load; its `publicDir` pointed at a staging folder is the expected route.
  - The screenshot composition: the background, screenshots-studio's device frames with the capture in their screens (move `mockup.png`, its measured screen opening and the drawn iPad frame in from compose.mjs), and the two-line headline with its highlight.
  - The copy file format, its loader and its checks: every locale has every headline and caption.
  - `devices.json`: each deck's store size and frame, which fastlane reads from part 13.
  - From compose.mjs: the pixel-size check on every output, pruning frames no capture produces any more, and copying the watch deck through untouched.
- **Decided:** fonts as compose.mjs has them (`-apple-system`, so SF on the Mac, with the system's CJK fallbacks). The background is a gradient from the app's colorsets until part 2's captured water arrives.
- **Left to this part:**
  - **The iPhone size.** Today's deck is 6.5" (1284 × 2778), scaled down from the 6.9" capture. Check Apple's current screenshot specification; if 6.9" (1320 × 2868) alone is accepted, use it, since it is the capture's own size.
  - Headline weight and highlight colour, phone size and position: a first pass, which part 3 settles.
- **Done when:** Remotion Studio shows screenshot 1 for en-US iPhone, and the CLI writes it at the store size into `marketing/studio/out/`.
- **README to fix:** none (Part IV is rewritten in part 14).
- **As built:**
  - **The project.** Remotion 4.0.532, React 19.3.0 and TypeScript 5.9.3, every version exact, with the lockfile tracked. `node_modules/` (which also holds Remotion's pinned Chrome Headless Shell, in `.remotion/`), `.stage/` and `out/` are ignored. A fresh checkout sets up with `npm ci` in `marketing/studio`, and the first render downloads the headless shell. The command line is TypeScript that Node runs directly with its built-in type stripping (`engines: node >=22.18`), so there is no build step:
    - `npm run studio` stages every capture on disk into `.stage/studio` and starts Remotion Studio on it. Anything that isn't a selector goes to Studio, such as `--port 3001` or `--no-open`.
    - `npm run render -- --lang en-US --device iPhone --frame 01` renders into `out/<locale>/<deck>/NN_Name.png`. A selector matches as loosely as the lanes' do. `--jobs N` (default 4), `--src` (default `fastlane/screenshots`) and `--out` (default `out/`) are the other flags; part 13 points `--out` at `marketing/screenshots`.
    - `npm run check` checks every Snapfile locale's copy and every design's water.
    - `npm run typecheck` runs tsc.
  - **Where things live.**
    - `cli/`: `main.ts` (the commands), `stage.ts`, `render.ts`, `copy.ts`, `colors.ts` (reads `.colorset` JSON, the Dark variant falling back to Any as iOS does), `repo.ts` (the Snapfile's locales, `devices.json`, PNG sizes), `select.ts` and `webpack.ts`.
    - `src/`: `Root.tsx` registers one `<Still>` per staged asset, filed in Studio as `Screenshots / <locale> / <deck>`, with ids like `en-US-iPhone-01-Walk` (Remotion allows only letters, digits and hyphens).
    - `src/designs.ts` holds the screenshot designs, keyed by frame (each with its water's colour family and an optional stand-in capture), and the preview's caption ids. It imports nothing, so Node and webpack both read it.
    - `src/types.ts` holds the staged data's types, and `src/screenshot/` and `src/devices/` hold the layout.
  - **How captures reach the bundle.** Each run stages into its own folder (`.stage/studio` or `.stage/render`), so a render never rewrites what a running Studio shows.
    - The folder holds `public/` (the captures, hard-linked from `fastlane/screenshots`) and `stage.json`, which holds every asset with its props resolved in Node: the capture's public path, the headline split into lines and highlighted runs, and the water's CSS colours.
    - The bundle imports `stage.json` through the webpack alias `@stage`. `remotion.config.ts` sets it for Studio, and `bundle()`'s `webpackOverride` sets it for a render.
    - **Hard links, not symlinks:** Remotion's file server `lstat`s each file and returns 404 for a symlink. The public folder itself can be one, though, so a render's bundle (in `.stage/render/bundle`) uses `symlinkPublicDir` and copies nothing.
    - Anything later parts add from outside the studio (regions files, creature art, takes) reaches the bundle the same way.
  - **Device frames.** The bezel is `src/devices/iphone-bezel.png`, git-moved from compose.mjs's `assets/mockup.png`. `src/devices/DeviceFrame.tsx` holds its measured screen opening and draws the iPad body in code, both ported from compose.mjs. compose.mjs now reads the bezel from the studio, so the live pipeline renders exactly as before.
  - **`devices.json`.** It lists each deck's `screenshot` size and `frame`: iPhone is 1320 × 2868 on `iphone`, iPad is 2064 × 2752 on `ipad`, and watch is 422 × 514 with no frame, copied through untouched after its size is checked. The iPhone and iPad entries also carry their `preview` size and App Store Connect set (886 × 1920 in `IPHONE_67`, 1200 × 1600 in `IPAD_PRO_3GEN_129`), since those are store sizes too.
  - **Copy.** `copy/en-US.json` holds all seven headlines and the six captions. The format is in its `_comment` and in `cli/copy.ts`.
    - A headline is at most two lines (`\n`), with exactly one `**highlight**` and at most six words in English.
    - A caption takes at most one highlight, or quotes the app as `{ "app": "<target>", "key": "<catalog key>" }`. A quote resolves to the locale's language, so de-DE reads `de` and pt-BR reads `pt`, while the Chinese scripts only match themselves. It must be a translated plain string, never a format string or one with variations. `companion` quotes `Onboarding.Concept.Tank.Headline`.
    - The check reports a missing file, headline or caption, an unknown key, and an em or en dash outside the CJK `——` and German `–` exceptions. It reports everything at once, before anything renders.
    - Until part 11, `npm run check` lists the eight missing copy files, and a render of any locale but en-US stops on its missing file.
  - **Frames.** The studio renders a frame when its capture is on disk and the frame has a design.
    - A capture with no design is reported and skipped (compose.mjs skipped a frame with no caption the same way). The upload's deck check is what refuses an incomplete deck.
    - `01_Walk` draws `01_Hero` through `standIn` until part 2 captures it.
    - Pruning works as compose.mjs's does: in each output deck the run touches, it deletes every `NN_*.png` that no capture and design produce, whatever `--frame` narrows the render to.
    - Every output's pixel size is checked against `devices.json`.
  - **The iPhone size: 6.9", 1320 × 2868, the capture's own size.** Apple's specification, read on 2026-10-03, makes the 6.5" set "Required if app runs on iPhone and screenshots for 6.9" display aren't provided", and fills the smaller sizes with scaled 6.9" or 6.5" screenshots. fastlane 2.240.1's deliver files 1320 × 2868 under `APP_IPHONE_67`. The current upload sits in the 6.5" set, and part 13's purge deletes every set before uploading, so the old set goes with it.
  - **First-pass design**, which part 3 settles:
    - **The headline** is SF Heavy (800), white, at 0.106 of the canvas width on iPhone, a little under Brainrot's (about 0.12). It sits centred in the space above the device, with tracking at -0.01em, line height 1.06 and a soft shadow.
    - **The highlight is a warm gold, `#FFD45E`.** It is the one colour that carries against every blue and teal of the app's water, and it echoes the gold bezel.
    - **Lines never wrap.** A line wider than 88% of the canvas scales the whole headline down, measured from a hidden copy at full size, so no browser ever breaks inside a word in any language. Tested with an over-long English line and a German one.
    - **The phone** is 86% of the width (the old deck drew 76%, Brainrot 67%, Cal AI 79%) and starts 21.2% down the canvas. Only its lower bezel runs off the bottom edge, so the capture and its tab bar stay whole. It has a soft drop shadow.
    - **The iPad** keeps compose.mjs's proportions for now: 74% of the width, from 19.8% down.
    - **The background** is Theme.Freshwater's Dark stops, top to bottom (Bubbles' water, and the set is Dark).
  - **Checked.**
    - en-US renders on both devices, with the watch frames copied through, in about 5 s.
    - Eight stills in four locales rendered four at a time through one browser.
    - Japanese and Traditional Chinese headlines fall back to Hiragino and PingFang TC in the headless shell, through the root's `lang`.
    - Remotion Studio shows `/en-US-iPhone-01-Walk` and hot-reloads an edited layout.
    - compose.mjs still renders 01_Hero with the moved bezel.
  - **Since part 3** the background is the captured water: `cli/colors.ts` and the designs' `water` colour families are gone, and each design carries a layout per device frame (part 3's As built).

## Part 2. Capture plumbing, and frames 1 and 2 captured

- **Status:** Built.
- **Needs:** nothing.
- **Job:** the capture side every frame needs, proven on the two frames that matter most.
- **Build:**
  - **Dark captures:** `dark_mode(true)` in the Snapfile, which sets the simulators' own appearance for the whole run.
  - **Regions:** each test records the frames of the elements its zoom-out is cut from, read by `AccessibilityID` (`XCUIElement.frame`, in points, with the screen's size in points so the studio scales by the PNG's own size). SnapshotHelper reaches the Mac's cache folder through `SIMULATOR_HOST_HOME`; the regions file goes the same way, and `organize_screenshots!` files it beside its PNG. Snapshot itself collects only PNGs, which is why organize has to. What has no accessibility element (the SpriteKit creature) gets a DEBUG-only one carrying its frame.
  - **Second screens:** a frame whose zoom-out is another screen (3 and 6) captures that screen in the same test (`XCUIScreen.main.screenshot()`, written the same way) as a part. Name and place it so `screenshot_test_index` keeps its one-test-one-frame mapping, `prune_retired_screenshots!` leaves it alone, and the upload never stages it.
  - **The water behind each screenshot:** a DEBUG view that draws a journey's or scene's water full screen with no chrome (the share cards' `ShareWaterBackdrop` already draws the gradient, the light rays and a still particle field without SpriteKit), captured once per device for each background the set uses, not once per locale.
  - **Frame 1's seed:** Bubbles the betta, sub-adult, Day 4, with today's walk under the bar, in Freshwater water, posed (`screenshotPose`).
  - **Frame 2's seed:** the Gallery at 12 of 32. The video's Gallery take uses it too (part 8), so curate it once: a mix of biomes, Bubbles among them, and frame 2's three tiles on the first screen. The dev roster names its jellyfish Bubbles; rename one of the two.
  - The old tests 01 to 07 retire; `08_WatchGlance` stays. Keep their seeds, which parts 4 and 5 may reuse; part 14 deletes whatever is still unused.
  - Once the suite captures `01_Walk`, remove its `standIn: "01_Hero"` from `marketing/studio/src/designs.ts` (part 1).
- **Left to this part:** whether frame 2's three tiles can all be on the Gallery's first screen. The grid runs in biome order (Freshwater, Amazon, Tropical Reef, Satoyama, Deep Sea), so the octopus and the firefly sit low; if they can't, pick three that can.
- **Done when:** an en-US capture on both devices leaves frames 1 and 2 with their regions, the backgrounds, and the watch frame as before.
- **README to fix:** none.
- **As built:**
  - **Where things live.**
    - **The suite**, `PixfinUITests/ScreenshotUITests.swift`: `testScreenshot01Walk`, `testScreenshot02Collect` and `testScreenshot08WatchGlance`, and the three helpers a frame's test calls after its `snapshot(_:)`: `recordRegions(of:_:)`, `capturePart(_:of:regions:)` (unused until parts 4 and 5) and `captureWater(_:)`. The tests for 01_Hero to 07_WidgetAndWatch are gone.
    - **The seeds**, in `Sources/Root/AppLaunch.swift`: `-uitest-screenshot-walk` and `-uitest-screenshot-collect` (`UITestLaunchArgument.screenshotWalk` and `.screenshotCollect`), with `walkTank`, `walkSteps` and `screenshotCollection(now:calendar:)` beside them. The old frames' seeds stay, and share one tank builder with the new one (`screenshotTank`).
    - **The water**, `Sources/GlanceShowcase/WaterShowcaseView.swift` (DEBUG): `RootView` swaps the whole app for it when `-uitest-screenshot-water <frame>` names one (`UITestLaunchValue.screenshotWater`). The vocabulary is `ScreenshotWater` in `Sources/SharedUI/UITestLaunchArgument.swift`, one case per frame, each raw value the frame's name. What each frame's water draws is `AppLaunch.screenshotWater(_:)`, beside the seeds.
    - **The scenes that belong to no journey** (Still Water, Open Water, Kelp Garden) are defined once, in `Sources/SharedUI/AmbientScene.swift`: their stops, particles and light rays. The app's Still Water, Gallery and Encyclopedia backgrounds and the glance backdrop draw from it, so a screenshot's water can't drift from the screen in its phone. Shipped code, behaviour unchanged: each case is what its screen spelled out before, and `SceneGradients.stillWater`, a second copy, went.
    - **The creature's frame.** SpriteKit draws the creature and the accessibility tree can't see into the scene, so while `screenshotPose` holds it still, `TankScene` reports where it draws it and `CreatureSimulationView` lays an invisible element over that frame (`AccessibilityID.Tank.creature`, DEBUG, and only while posed).
    - **The lane**, `fastlane/Fastfile`: `file_capture_extras!` (new), and `organize_screenshots!` and `prune_retired_screenshots!` taught about what sits beside a frame. `dark_mode(true)` in `fastlane/Snapfile`, and `fastlane/water` in `.gitignore`.
  - **What a capture run leaves,** all ignored and regenerable:

    ```
    fastlane/screenshots/<locale>/<deck>/01_Walk.png         the capture
    fastlane/screenshots/<locale>/<deck>/01_Walk.json        its regions
    fastlane/screenshots/<locale>/<deck>/03_GrowUp/card.png  a second screen, with card.json (parts 4 and 5)
    fastlane/water/<deck>/01_Walk.png                        the water behind the frame
    ```

    A second screen goes in a folder named after its frame, never beside the frame's PNG: every `NN_*.png` directly in a deck is a frame to the upload, the prune and the studio (`framesIn`), and a folder is none of those. A part is never a `snapshot(...)` call, so `screenshot_test_index` keeps one test to one frame. Re-capturing a frame drops its old regions and parts, and pruning a retired frame takes its PNG, its `.json` and its folder.
  - **How they get there.** The suite writes them to `~/Library/Caches/tools.fastlane/pixfin/`, reached through `SIMULATOR_HOST_HOME` as SnapshotHelper reaches its own folder, beside snapshot's `screenshots/` rather than in it, since snapshot copies only PNGs and empties that folder after every pass:

    ```
    pixfin/<language>/<device>-01_Walk.json
    pixfin/<language>/<device>-03_GrowUp+card.png    and +card.json
    pixfin/water/<device>-01_Walk.png
    ```

    The language is snapshot's folder name (its `locale.txt` when it was given a locale, its language otherwise), and the device is the simulator's name, snapshot's own prefix. The lane empties the folder before capturing, and `file_capture_extras!` files everything once the run is done and removes it. Outside a fastlane run there is no language, and the suite writes nothing.
  - **The regions file** holds every frame in points from the screen's top left, with the screen's size in points, so the studio scales by the PNG's own width (3× on the iPhone, 2× on the iPad). Each region names the accessibility id it was read from:

    ```json
    {
      "regions": {
        "stepsBar": { "element": "tank.bar.steps", "x": 37.7, "y": 744, "width": 366.3, "height": 36 }
      },
      "screen": { "width": 440, "height": 956 }
    }
    ```

    - **01_Walk:** `creature` (the posed betta), `name` (the name button), `dayLine` ("Day 4 · Sub-adult", the label that carries `Tank.root`), `stepsBar` and `dailyWalk`. The steps panel the zoom-out cuts has no id of its own: it is `stepsBar` and `dailyWalk` together, grown by the glass panel's 16 pt padding.
    - **02_Collect:** `tile1` to `tile3`, the river dolphin, the river stingray and the betta (`gallery.cell.<species>`), each the tile's square with its caption under it.
    - **Read from one snapshot of the accessibility tree,** after the capture. Asking element by element cost 3 to 6 s apiece on these screens, 69 s and 135 s a test, on every pass of every language; one snapshot brings each test to about half a minute, its water capture included.
  - **The water** is the app's own, drawn as a still by `WaterShowcaseView` from the share cards' pieces: the gradient with its hue shift, the light rays, a storm's surface, and `StaticParticleField` at the still-frame density. Not `ShareWaterBackdrop` itself, which washes and thins the bands a card writes on. Full screen, with no status bar or system overlays, in the simulators' Dark, and with a seeded scatter, so the same picture every run. It is captured once a device per run rather than once a locale: `captureWater` skips a frame's water when an earlier pass on that device has it, and every run starts on an empty cache, so it takes its own. It comes out at the capture's own size, which is the store size on both decks.
    - **01_Walk's** is Bubbles' journey, `freshwater-drift`, at the keyframe the seeded tank draws, found by `WatchTankSnapshot.glanceWater`, the rule the widget and the watch use, so the water behind the phone is the water in it. The app's twilight light shafts go over it: Freshwater's journey has none of its own, and a background is a wide field of water under a headline, which reads flat without the depth the creature gives the tank. They are the shafts the Gallery and the Encyclopedia draw (`LightRays.twilight`), so nothing outside the phone is invented.
    - **02_Collect's** is the Gallery's Open Water, shafts and bubbles, as the Gallery draws it.
  - **Frame 1's seed:** Bubbles the betta on Day 4 of tank #1 (started three days ago at 08:30), 34,420 of 40,000 steps: past the sub-adult line at 30,000 and a day's goal from mature. Today's walk reads the curated week, so it shows "Today 6,968 / 6,400", "Goal met" and "Keep it up and Bubbles finishes growing tomorrow." ("tomorrow" doesn't date the capture, as a weekday would). Four days active, sound on.
  - **Frame 2's seed:** `screenshotCollection`, 14 tanks raised back to back up to yesterday: 12 species from all five biomes, with Bubbles' betta as tank #1, so the preview's star is in the collection it shows, and the clownfish and the goldfish raised twice, so two cells carry a ×2 badge (a grid of ones looks staged). The header reads 12 / 32 species, 1 / 5 habitats (Freshwater), "Closest Tropical Reef · 4 to go", 14 creatures raised and 111 days active. No tank runs.
  - **The three tiles are the river dolphin, the river stingray and Bubbles' betta,** the call this part was left. The octopus and the firefly can't be on the iPhone's first screen, which holds the header, Freshwater and the Amazon's first row; the reef and Satoyama are further down. Of that screen's collected tiles (goldfish, betta, guppy, stingray, dolphin) these three are three kinds of animal, a mammal, a ray and a fish, where three fish would only say "fish", and the betta ties frame 2 to frame 1. The test fails if a tile isn't whole above the tab bar (on the iPad, whose tab bar sits at the top, above the screen's bottom edge).
  - **Opening the Gallery:** the test waits for the theme step the app opens on, then `openTab` finds the tab by its id on the iPad, whose tab bar sits at the top and carries the tab items' ids (`tabBars` finds no Gallery button there), and by its position on the iPhone, whose tab bar carries none.
  - **"Bubbles" is the betta's alone now.** The dev roster's jellyfish, and the old completed-tank seed's, is Luna, a moon jellyfish's name. `GalleryEntrySnapshotTests` keeps the name Bubbles in its own fixture, so its recorded baseline stays valid.
  - **Dark:** `dark_mode(true)` writes each simulator's appearance while it is shut down, before snapshot boots it. On iOS 27, `xcrun simctl ui <udid> appearance dark` on a booted simulator reached apps only after a reboot, which part 7 needs to know.
  - **Xcode 27 has no Simulator app** (Device Hub took its place), so the lane's `open -a Simulator` ended the run before it captured anything. The lane now opens it only when the active Xcode has one, and snapshot's own open (`headless(false)`) only prints its error. Headless iOS 27 simulators ran every pass without the AX-loaded timeout.
  - **snapshot runs a pass again when its xcodebuild ends with anything but a test failure** (exit 65), up to 20 times, whatever `number_of_retries` says: it takes any other exit for a failing simulator. Seen once here: after a failed test, an iPad pass's xcodebuild sat on "Resolve Package Graph" for four minutes, was stopped, and snapshot ran the pass again.
  - **The iPad captures carry two things of iPadOS 27's own:** the app's name in the status bar (the Debug build's "Pixfin Dev") beside the run's real date, which `simctl` can't override, and a window's resize arc in the bottom-right corner. Part 12 now says so; the water has neither.
  - **Captures leave out the Dynamic Island.** `XCUIScreen.main.screenshot()`, which SnapshotHelper and the suite's own captures use, draws the screen without it; `xcrun simctl io screenshot` draws it. Part 7 records through `simctl` and `devicectl`, so it should look.
  - **The stand-in is gone** from `designs.ts`: `01_Walk` renders from its own capture. The `standIn` field stays, for a frame designed ahead of its capture.
  - **Checked:**
    - `fastlane screenshots lang:en-US`, run twice, the second time on the final code: on both devices it leaves `01_Walk` and `02_Collect` with their regions, the four water captures, and `watch/01_Glance.png` at 422 × 514 as before, with snapshot's table green on both. The first run also pruned the old frames from every language's decks: 135 files, 01_Hero to 07_WidgetAndWatch and the older 06_Stats and watch 02_LogWater.
    - Every region, drawn over its capture, lands on its element on both devices, and every capture and every water is Dark.
    - The organizer, against a fake run in a scratch tree: regions filed beside their frame, parts into its folder, a re-captured frame's stale regions and parts dropped, a retired frame's PNG, regions and folder pruned, the water filed by device, and the cache emptied.
    - `npm run render -- --lang en-US --device iPhone --frame 01` renders `01_Walk` from its own capture. `npm run typecheck` passes, and `npm run check` lists only the eight copy files part 11 writes.
    - The unit tests of the targets the part touches: SharedUITests, TankBackgroundTests, GalleryTests, EncyclopediaTests, AppDependenciesTests, CreatureSimulationTests, RootTests and WidgetsTests, 633 of 634 passing, the one failure a test of the iPad mockup's button geometry, which nothing the part changed reaches. GalleryEntrySnapshotTests passes against its recorded baselines; the other snapshot suites weren't run, since a run records any baseline it finds missing. The AllTests plan itself doesn't build at this commit, on stale test files the part didn't touch. The app builds in Release.
    - A pass runs the three tests in 65 to 77 s.

## Part 3. Frames 1 and 2 designed

- **Status:** Built.
- **Needs:** parts 1 and 2.
- **Job:** the two screenshots that sit beside the video in search, for en-US iPhone.
- **Build:**
  - **The zoom-out:** a region cut from the capture, enlarged, with a rounded mask and a soft shadow, overlapping the phone's edge (Cal AI's `IMG_0634.PNG` is the reference).
  - **Frame 1:** the steps panel as the zoom-out, and Bubbles swimming out past the phone: the sub-adult betta from `Packages/CreatureArt`, drawn larger than in the phone and centred where the regions file puts the creature, so it covers the fish in the phone and breaks the frame's edge. The panel has no region of its own: it is `stepsBar` and `dailyWalk` together, grown by the glass panel's 16 pt padding, and `creature` is where the phone draws the betta (part 2's As built has the file's format).
  - **Frame 2:** three gallery tiles popping out of the grid: `tile1` to `tile3`, the river dolphin, the river stingray and the betta, each region the tile's square with its caption under it.
  - Part 2's captured water behind both: `fastlane/water/<deck>/<frame>.png`, at the capture's own size, which is the canvas's on both decks. Today `Screenshot.tsx` draws each design's `water` colour family (`src/designs.ts`) as a gradient; the captured water replaces it.
  - The regions files (`fastlane/screenshots/<locale>/<deck>/<frame>.json`), the captured water and the betta sprite reach the bundle the way captures do (part 1): `cli/stage.ts` reads the regions into each still's props and hard-links the images into the stage's `public/` (Remotion's file server refuses symlinks).
- **Left to this part:** the layout itself: render, compare with the references, adjust, until it holds up beside them.
- **Done when:** frames 1 and 2 hold up beside the references, judged in the part, with the reasoning in As built.
- **README to fix:** none.
- **As built:**
  - **Where things live.**
    - `src/designs.ts`: each design has an `iphone` layout and may have an `ipad` one (`FrameLayout`: its `cutouts` and its `creature`, read through `layoutFor`); without one, the iPad draws the iPhone's. A `Cutout` names the regions whose union it cuts, its `grow` and `cornerRadius` in the capture's points, its `scale` as a share of the capture's own pixels (1 is pixel for pixel, the most it may be), and an optional `rotate` (degrees) and `offset` (points). A `CreatureBreakout` names the sprite (`species`, `stage`), the region it's centred on, and its `width` as a share of the canvas, never more than the sprite's own pixels.
    - `cli/stage.ts` resolves each still in Node: the capture's size, its water (`fastlane/water/<deck>/<capture>.png`, beside the captures root as the lane files it, `waterRoot` in `cli/paths.ts`), its regions (`cli/regions.ts`: the named regions' union, grown, kept on the screen and rounded out to whole capture pixels) and the sprite (`cli/art.ts`, through its imageset's `Contents.json`). They're hard-linked into the stage's `public/` under `captures/`, `water/` and `art/`. A missing water or regions file, an unknown region or a missing sprite fails a render and skips the still in Studio, naming what's missing.
    - `src/devices/DeviceFrame.tsx`: `capturePlacement` is where a capture lands in its frame. The frame draws the capture by it, no longer by `object-fit`, and everything drawn over the device is placed by it, so a zoom-out lands on the pixels it came from.
    - `src/screenshot/Lifted.tsx`: `Cutout` (the region in its rounded mask under a soft shadow, on whole canvas pixels) and `Breakout` (the sprite, its drop shadow following its outline).
    - The colorset gradient is gone with the designs' colour families: `cli/colors.ts` is deleted, and `npm run check` checks the copy and what each design asks of the repo (its sprite and its scales).
  - **The layout, on the iPhone** (`LAYOUTS.iphone` in `src/screenshot/Screenshot.tsx`):
    - **The headline** is SF Heavy at 0.112 of the canvas width, up from part 1's 0.106, which read lighter than Brainrot's at search-result size, and a line may run to 0.9 of the width. White, with part 1's gold `#FFD45E` highlight and soft shadow. Both headlines fit at full size, so the two frames' type matches.
    - **The phone** is 0.8 of the width (part 1's 0.86), its top at 0.2 of the height, whole on the canvas with water under it, as Cal AI's and Strava's are. At 0.86, a zoom-out drawn at its own pixel size, the most it may be, overhung the phone by 2.5% a side and read as part of the screen. At 0.8 the phone draws the screen at 0.72 of its pixels, so a piece drawn pixel for pixel is 1.39 times the phone's size and clearly overhangs it, as Cal AI's card does.
  - **Frame 1.** The steps panel pixel for pixel (1200 × 345 px, on its 20 pt corners), centred on the panel in the phone and overhanging it by 72 px a side. Bubbles is the sub-adult sprite at 0.92 of the canvas width (1214 px of its 1363), centred on the `creature` region: it covers the betta in the phone, and its tail and head run past both sides of the phone to 53 px from the canvas edge. Without people the creature is the face, so it's the biggest thing in the frame. The day line stays in the phone: it isn't in the panel, and cutting it into the zoom-out would draw a panel the app doesn't have.
  - **Frame 2's tiles are the guppy, the river stingray and the river dolphin, not the betta**, which reverses part 2's pick:
    - A card drawn over its own tile has to cover that tile and its caption without cutting into anyone else's text, and on the phone the betta's tile has text close on three sides: the Freshwater header's count 17 pt above, its neighbours' captions either side, the Amazon header 28 pt below. Drawn more than about 1.2 times the phone's size it cuts into one of them, and at 1.2 the lift barely reads (tried). The guppy's tile ends its row with nothing to its right, and the stingray's and the dolphin's have only the grid's next row under them.
    - A fanned hand of the three across the Amazon row was tried too and dropped: it put the betta under the "Amazon River" header, as if it lived there, and left its own tile showing in the Freshwater row.
    - The betta stays in the grid beside the guppy, and frame 1 has it big. Still three kinds of animal: a fish, a ray and a mammal. The suite's `collectTiles` records the guppy as `tile3`, and frame 2 was re-captured for en-US on both devices.
  - **Frame 2's cards.** Each is its cell, the tile and the caption under it, with 4 pt of the water around it and 18 pt corners concentric with the tile's 14, at 0.98 of the capture's pixels (1.36 times the phone's). The guppy's is turned 4°, the stingray's -2° and the dolphin's 5°, the dolphin's on top. The guppy's and the dolphin's run off the phone's right edge, and the stingray's sits between the Amazon header and the tab bar. The offsets come from checking each card's corners against the header and caption extents measured off the en-US capture, with 2 pt to spare. Every other locale's header and caption under a card's edge is shorter than en-US's (the longest, the Japanese angelfish caption, ends 12 pt short of the stingray's card), but a render per locale is still part 11's check.
  - **The iPad** draws a first pass of each design's `ipad` layout, for part 12 to replace: the panel at 0.85 of its pixels, the betta at 0.62 of the canvas (the sprite is too narrow for more, so here it only covers the betta in the device), and the tiles in their own places at 0.8.
  - **The app's particles are live, so every capture has its own bubbles.** In this frame 1 one sits behind the steps panel's glass at the end of the bar, and part 13's re-capture will put them elsewhere. Re-capture if one lands where it reads as a fault.
  - **fastlane needs a UTF-8 locale.** From a shell without one, `fastlane screenshots` stops before capturing on "invalid byte sequence in US-ASCII"; `LANG=en_US.UTF-8 LC_ALL=en_US.UTF-8` fixes it.
  - **Checked:**
    - `npm run render -- --lang en-US` renders both frames on both devices and copies the watch frame through, and two runs give byte-identical files. `npm run typecheck` passes, and `npm run check` lists only the eight copy files part 11 writes.
    - Both frames judged beside Cal AI's, Strava's and Brainrot's first screenshots, at search-result width and at product-page width.
    - `fastlane screenshots test:02 lang:en-US` captures frame 2 with the guppy's region on both devices, the suite's test passing on each.
    - Remotion Studio stages and serves all four stills.

## Part 4. Frames 3 to 5

- **Status:** Built.
- **Needs:** part 3.
- **Job:** capture and design screenshots 3, 4 and 5 on the patterns part 3 set.
- **Build:**
  - **Capturing them** follows part 2. Each frame gets a case in `ScreenshotWater`, its raw value the frame's name, and a line in `AppLaunch.screenshotWater(_:)` saying what its water draws; its test calls `recordRegions(of:_:)` after its `snapshot`, `capturePart(_:of:regions:)` for a second screen once it has navigated there, and `captureWater(_:)` last, since that relaunches the app. A journey's water is `.journey(_:theme:addingRays:)`, from `JourneyRepository.scene(journeyID:theme:progress:)` or a tank's `WatchTankSnapshot.glanceWater` (a finished tank's is its journey's last keyframe); a scene that belongs to no journey is `.ambient(_:)`.
  - **Designing them** follows part 3: each frame is an entry in `SCREENSHOT_DESIGNS` (`src/designs.ts`) with an `iphone` layout, its cutouts and any creature. A zoom-out cut from a second screen is new: `Cutout` cuts from the frame's own capture and draws the piece over the spot it came from, so frame 3's needs a source part and a place of its own.
  - **Frame 3:** Bubbles' finished tank ("Tank complete!", 5 days, 40,000 steps) in the phone, and the Progress tab's Your companion card captured as a second screen in the same test. The card dates each stage from the mock's step history, so the seed needs one; the dates are the capture's, which a screenshot may show (only the preview avoids dates).
  - **Frame 4:** the Progress tab with the plan. `-uitest-screenshot-progress` already curates a plan six weeks old; its tank is a goldfish, so make it Bubbles. The zoom-out is Goals met with the week's rings.
  - **Frame 5:** the tour's `different` page with *"I broke my streak and gave up"* among the reasons, so its streak row leads. That needs a DEBUG seed opening the tour on a given page with given answers. The zoom-out is that row.
- **Left to this part:** which water is frame 4's "calm teal".
- **Done when:** frames 3 to 5 hold up beside the references and frames 1 and 2, with the reasoning in As built.
- **README to fix:** none.
- **As built:**
  - **Where things live.**
    - **The suite**, `PixfinUITests/ScreenshotUITests.swift`: `testScreenshot03GrowUp`, `testScreenshot04Plan` and `testScreenshot05NoStreaks`. `launchScreenshot` leaves the tour up with `onboardingSeen: false`. `bringWhollyOnScreen(_:)` scrolls until an element is whole between the bars, for a second screen whose zoom-out is that element: on the phone, Your companion opens under the tab bar. `recordRegions` now returns the navigation bar's frame beside the tab bar's (`OnScreen`).
    - **The seeds**, in `Sources/Root/AppLaunch.swift`: `-uitest-screenshot-grow-up` (`UITestLaunchArgument.screenshotGrowUp`, with `grownTank`, `grownDailySteps` and `grownWalks` beside `walkTank`) and `-uitest-screenshot-no-streaks` (`.screenshotNoStreaks`). 04_Plan takes up `-uitest-screenshot-progress` (`.screenshotProgress`), its tank now Bubbles. The water is `ScreenshotWater.growUp`, `.plan` and `.noStreaks` in `AppLaunch.screenshotWater(_:)`, a tank's drawn through `tankWater(_:steps:)`, which 01_Walk's now uses too.
    - **A tour opened on a page:** `-uitest-onboarding-page <name>` (`UITestLaunchValue.onboardingPage`), the page's name in accessibility ids (`different`), read by `RootFeature.State.init` (DEBUG, under `uiTestRun`, on a launch that shows the tour) through `OnboardingFeature.State(openingOn:)` (DEBUG). The page reads its answers from the profile, which the seed writes before the store exists.
    - **Dated walking:** `MockHealthKitService.setWalks(_:)` (DEBUG) makes a list of dated batches the whole of what the mock has walked. Every other write is dated now, which would put a tank's whole walk on today and date every stage on Your companion today.
    - **The cards' ids:** `AccessibilityID.Progress.goalsMetCard` and `.companionCard`, each set on a container (`.accessibilityElement(children: .contain)`), so it stays on the card and the heading and stages inside keep their own ids. Shipped code, view-only: `GoalsMetCard` became a container to carry it, as the cards under it already are, and `CompanionCard` already was one.
    - **The different page's lines:** `AccessibilityID.Onboarding.differentTitle(card:)` and `differentLine(card:reason:)` (DEBUG) name invisible elements laid over a card's title and over each line's row (`CaptureMarker`, in `Sources/Onboarding/OnboardingDifferentScreen.swift`), there only while `screenshotNoStreaks` is set, when the cards also become containers. A shipped card is one element to VoiceOver, so nothing inside it has a frame of its own; and an element made of a line's words takes the frame of the words, where the cut wants the row's.
    - **The studio**, `src/designs.ts`: a `Cutout` may name a `part`, a second screen of the frame (`<deck>/<frame>/<part>.png` and its regions file), which `cli/stage.ts` stages as `captures/<locale>/<deck>/<frame>/<part>.png`; `over`, the regions of the frame's own capture it is drawn over, which a part's cutout must name (`npm run check` says so); `pin: "top"` or `"bottom"`, the edge of the piece that stays on the same edge of its spot as the piece is enlarged, so it grows one way only; and `grow` as `[across, down]`. `StagedCutout` carries the piece's image, its spot and its pin, which `Cutout` in `src/screenshot/Lifted.tsx` draws from.
  - **Frame 3, 03_GrowUp.**
    - **The seed** is frame 1's tank a day on: Bubbles' tank #1 finished on Day 5 (started four days ago at 08:30) at its whole 40,000 steps, with the record it archived (5 days, 40,000 steps), five days active and sound on. The mock holds the five days' walking, 6,180, 9,040, 8,760, 10,440 and 5,580, each day after the first crossing one of the betta's lines (10,000, 20,000, 30,000, 40,000), so Your companion dates hatchling to mature a day apart, the hatchling on the day the tank started. The first four days come to frame 1's 34,420, and Day 5 is the day the preview's Bubbles grows up on.
    - **The phone:** "Tank complete!", Bubbles, "Your betta has fully matured." and the grown betta, posed, over the stats, the button and the tab bar. **The second screen:** the Progress tab, scrolled until Your companion is whole, its stages dated (Sep 29 to Oct 3 in this capture: the days of the run, which a screenshot may show) over "Bubbles grew up in 5 days." The test waits for a stage whose words carry a digit, which in any language means the card has its days.
    - **The water** is Bubbles' journey at its last keyframe, which is what a finished tank draws (`WatchTankSnapshot.glanceWater`), under the twilight shafts, as frame 1's is.
    - **The zoom-out** is the card pixel for pixel, 1226 × 647 px, 85 px past the phone a side, on the card's own 20 pt corners. It is pinned by its bottom to the button's and moved 109 pt down, so its bottom meets the screen's: it covers the stats, the button and the tab bar, whose labels peeked out under it when it sat on the button alone, and it grows up only into the water under the betta, so the title and the betta stay whole above it.
  - **Frame 4, 04_Plan.**
    - **The seed** is `screenshotProgress`'s with Bubbles the betta for the goldfish Goldie. Both are five-stage fish, so every number the curated history gives holds: a juvenile, its stages dated, the sub-adult due tomorrow. `ProgressUITests` looks for Bubbles on Your companion, and `CuratedHistoryTests` builds a betta.
    - **The phone:** the Progress tab from its top: "31 goals met" with this week's rings (five met, two partway), Your plan at 6,400 a day, and Plan progress.
    - **The water, the call this part was left: Quiet Pond at its first keyframe, under the twilight shafts.** The phone draws no water here (the tab is plain ground), so the background is free to be the set's calm teal. Quiet Pond is Freshwater's still scene, in Bubbles' biome, and its first keyframe is its tealest (its hue ramp starts 12° toward teal), with its duckweed drifting over it. It breaks the run of violet around it: frames 1 and 3 are Bubbles' water and frame 5 is Firefly Dusk. Open Water, Still Water and Kelp Garden are frames 2, 6 and 7's.
    - **The zoom-out** is Goals met pixel for pixel, 1225 × 528 px, 84 px past the phone a side, on its own 20 pt corners. Pinned by its top, so it grows down over Your plan's header: centred, it covered the bottom half of the tab's large title, which read as a fault.
  - **Frame 5, 05_NoStreaks.**
    - **The seed** is the tour's answers up to the different page: a genji firefly called Hotaru (the firefly frame 2's collection raised) chosen in its firefly-dusk tank, so the tour draws Firefly Dusk behind its pages, the purple the set wants; goals, activity and obstacles answered; and other apps tried and dropped for the streak alone, so the streak pair leads both cards in the heavier weight. Two of Pixfin's lines say Hotaru.
    - **The test opens the tour on the page** rather than walking there: it is the tour's eleventh page, and the companion page's carousel drifts under the tap that chooses a creature.
    - **The water** is Firefly Dusk at its first keyframe, as the tour draws it, with its moonlight rays and its fireflies.
    - **The zoom-out** is Pixfin's title and its streak line, "No streaks. Miss a day and lose nothing.", with its check: the card's width (its 16 pt padding either side of the line) and 9 of the 10 pt under the line, so nothing of the next line is cut. 1176 × 224 px, 60 px past the phone a side, on the card's own 16 pt corners. The line alone was tried first and read as a stray bar; under Pixfin's name it reads as Pixfin's answer to the line on the card above. Pinned by its bottom, so it grows up over the gap between the cards, to just under "Easy to forget", and the next line stays whole under it.
  - **The set, judged** beside Cal AI's `IMG_0634.PNG`, Strava's and Brainrot's, at product-page width and at search-result size, and beside frames 1 and 2: each frame is one zoom-out drawn pixel for pixel, 1.39 times the phone's size and overhanging it as Cal AI's card does, under the same headline type, so the five read as one set. Frames 1, 3 and 5 share violet water, and 2 and 4 break the run.
  - **The iPad** draws a first pass of each, for part 12: frame 3's card pixel for pixel over the button, moved 40 pt down; Goals met at 0.85, pinned by its top; and frame 5's piece at 0.85, pinned by its bottom, which is a long thin strip there, since the iPad's card runs the screen's width.
  - **Checked:**
    - `fastlane screenshots test:03,04,05 lang:en-US`, then `test:03,05` on the final code: the three tests pass on both devices, 03 in about a minute a pass, 04 in 40 s and 05 in 25 s, so a pass of the whole suite is now about three minutes. They leave the frames with their regions, 03_GrowUp's card with its regions, and the three waters. Every region, drawn over its capture, lands on its element on both devices.
    - `npm run render -- --lang en-US` renders the five frames on both devices and copies the watch frame through, two runs give byte-identical files, and frames 1 and 2 are byte-identical to part 3's. `npm run typecheck` passes, and `npm run check` lists only the eight copy files part 11 writes.
    - The AllTests plan doesn't build on dev, on stale test files another session is fixing, so the unit runs were of the targets this part touches, through a scheme of their own: RootTests and AppDependenciesTests pass (127 tests), and so do CuratedHistoryTests and ProgressGoalsMetTests. A run of OnboardingFeatureTests beside them reported 58 issues: 55 a test reading an onboarding profile another test in the suite had written (the walk time, the source, the obstacles forget and weather, all its own tests' answers), and 3 the reminders page reading an unimplemented `\.date`. Nothing this part changed is on either path. The app builds in Release.

## Part 5. Frames 6 and 7

- **Status:** Built.
- **Needs:** part 3.
- **Job:** capture and design screenshots 6 and 7.
- **Build:**
  - **Frame 6:** the phone shows Pixfin's own Home tab, the tank, as Strava's phone shows its own Home. No iOS Home Screen.
  - **Frame 6's zoom-outs:** the widget and the Apple Watch, drawn by the app as today's widget-and-watch screenshot already is (`GlanceShowcaseView`: the real widget view, and the real watch page in the app's watch bezel, `watch-bezel.imageset`), so they follow the app's language like everything else. Captured as the frame's second screen (`capturePart`, part 2) and cut out with its regions (the widget by its rounded corners, the watch by the bezel artwork's own alpha), then laid over the phone the way Strava's watch overlaps its phone. Since part 4 a `Cutout` can be cut from a part (`part`), drawn over regions of the frame's own capture (`over`), grown from one edge (`pin`) and moved (`offset`), which is what the widget needs. Its mask is a rounded rectangle (`cornerRadius`) and nothing else, so cutting the watch by the bezel's alpha is new: a mask image in the studio, laid on the watch's region.
  - The tank, the widget and the watch show the same creature in the same state: seed the tank from `GlanceShowcaseFixture`, or the fixture from the tank's seed. The watch deck (`08_WatchGlance`) draws from the same fixture, so it follows.
  - **Frame 7:** a species page with its photo, and one "Did you know?" fact as the zoom-out. If the fact sits below the fold, the suite's `bringWhollyOnScreen(_:)` (part 4) scrolls it whole between the bars before the snapshot.
  - **Their water,** captured as part 2 captures it: frame 6's Still Water is `.ambient(.stillWater)` and frame 7's Kelp Garden `.ambient(.kelpGarden)`, the app's own scenes from `AmbientScene`.
- **Left to this part:** frame 6's creature, so the phone doesn't repeat frame 1's betta (frame 2's cards are the guppy, the river stingray and the river dolphin, and `GlanceShowcaseFixture`'s creature, which the watch deck draws too, is a guppy); and frame 7's species, with a striking photo and a fact that lands in a few words (the mantis shrimp's colour vision, the electric eel's 860 volts).
- **Done when:** frames 6 and 7 hold up beside the references and the rest of the set, with the reasoning in As built.
- **README to fix:** none.
- **As built:**
  - **Where things live.**
    - **The suite**, `PixfinUITests/ScreenshotUITests.swift`: `testScreenshot06Glance` and `testScreenshot07Facts`, with the species and fact frame 7 shows (`factsSpecies`, `factsFact`).
    - **The seeds**, in `Sources/Root/AppLaunch.swift`: `-uitest-screenshot-glance` (`UITestLaunchArgument.screenshotGlance`), with `glanceWalks(for:now:calendar:)` beside it. Frame 7 takes up `-uitest-screenshot-collect`, 02_Collect's collection, so the entry's line about the reader's collection agrees with the Gallery the deck shows. The water is `ScreenshotWater.glance` (`.ambient(.stillWater)`) and `.facts` (`.ambient(.kelpGarden)`).
    - **The tank on all three of frame 6's surfaces** is one definition, `GlanceShowcaseFixture` in `Sources/GlanceShowcase/GlanceShowcaseView.swift`, public now: the seed seats its `tank(now:calendar:)` at its `lifetimeSteps`, and the widget and the watch draw its `snapshot(now:)`. The watch deck (`08_WatchGlance`) draws it too, so the wrist's frame is Sunny now.
    - **The second screen of frame 6** is `GlanceShowcaseView`, taken up from the retired 07_WidgetAndWatch frame through `-uitest-screenshot-glances`: the widget and the watch on black, each an element of its own (`AccessibilityID.GlanceShowcase.widget` and `.watch`), the field behind them carrying the screen's id. The watch's band is drawn whole to its cropped ends, unfaded (`WatchGlanceMockup`'s `fadesStrap`, shipped code defaulting to the fade, so onboarding's watch is unchanged).
    - **The entry's ids**, shipped code, view-only: `AccessibilityID.Encyclopedia.speciesName` on the name and scientific name (already one element), `.didYouKnow` on the heading, and `.fact(_:)` on each species fact's row, set on a container (`.accessibilityElement(children: .contain)`) so VoiceOver reads the words as before while the row, sparkle and all, carries the id.
    - **The studio**, `src/designs.ts`:
      - A `Cutout` may name a `mask` (`CutoutMask`: a Swift target, an imageset in its asset catalog, and the region the app drew it over): the app's own artwork, whose alpha cuts the piece in place of its rounded corners. `cli/art.ts`'s `appImage` reads it through the imageset's `Contents.json` (`appAssets` in `cli/paths.ts`), and `cli/stage.ts` lays it exactly on the region, unrounded (`exactPixelRect` in `cli/regions.ts`), staged as `art/<target>/<file>`. `Cutout` in `src/screenshot/Lifted.tsx` draws it as a CSS mask, with the lift shadow as a `drop-shadow` filter on a wrapper (a filter on the masked element would be masked away), and loads the artwork through `<Img>` as well, since Remotion doesn't wait for a CSS mask.
      - `across: "screen"` centres a piece on the screen across, rather than on its spot, for a spot that is a left-aligned line of text whose width changes with the language; its offset then moves it off the screen's middle.
      - `pin: "above"` and `"below"` set a piece against its spot rather than on it: its bottom edge on the spot's top, or its top on the spot's bottom, so it never covers the spot however tall it comes out in a language.
  - **What a capture leaves**, beside part 2's: `06_Glance.json` (`creature`, `name`, `dayLine`, `stepsBar`, `dailyWalk`), `06_Glance/glances.png` with `glances.json` (`widget`, `watch`), `07_Facts.json` (`name`, `didYouKnow`, `fact`), `07_Facts/fact.png` with `fact.json` (`fact`), and the two waters.
  - **Frame 6, 06_Glance.**
    - **The creature is Sunny the clownfish**, the call this part was left. The headline says "fish", so a fish; not the betta, which is frame 1's, nor the guppy, which is frame 2's card and whose sub-adult is a drab grey-green at the size a widget and a watch draw a creature. The clownfish is the catalog's quickest fish to name at those sizes, a compact silhouette that fills a small tile, and its orange is the complement of the reef's dark teal water, which all three surfaces draw it over. Sunny is its name in 02_Collect's collection and the dev roster.
    - **The state** is an experienced reader's: tank #15 on Day 10, a sub-adult at 53,600 of 60,000 steps, a day's goal from growing up, so the line under the bar reads "Keep it up and Sunny finishes growing tomorrow" ("tomorrow" doesn't date the capture, as a weekday would). Today's walk is the showcases' own, 4,800 of 6,400 (`TankWidgetShowcase.illustrativeWalk`, which onboarding draws too, so it stays): an open ring, which is what a glance is for. The tank in the phone reads it from Health, so the seed walks the HealthKit mock day by day (`setWalks`) rather than reading the curated history, whose today is a met goal: the week before today averages the goal less the 500-step stretch, today is 4,800, and the tank's first two days walk the rest.
    - **The phone** is the Home tab: "Sunny", "Day 10 · Sub-adult", the posed clownfish, the steps panel with today's walk, the tab bar. **The second screen** is the medium widget (374 × 170 pt) and the watch (334 pt wide) on black.
    - **The widget** is lifted pixel for pixel (1122 × 510 px) over the top of the tank, from the name row down, centred on the screen: it overhangs the phone's body by 33 px a side, as frames 1 and 3 to 5's pieces do, and covers the top row and day line it repeats, leaving the status bar above it and the clownfish in the phone below. Its 24 pt corners are the ones the app clips it to.
    - **The watch** is cut by `watch-bezel`'s alpha and drawn at 0.62 of its pixels (621 px, 47% of the width), over the phone's lower right, its bottom band past the phone's bottom edge, 65 px clear of the canvas's right edge and 78 px clear of its bottom. Strava's watch overlaps its phone's lower right with half of it off the phone; the phone stays centred here, as in the rest of the set, so the watch overhangs less and carries more size instead. It covers the right of the steps panel and the tab bar, whose words it repeats. The three clownfish run down a diagonal: the widget's, the phone's, the watch's.
    - **Its band ends flat**, as Strava's does, rather than fading as the app's page fades it: in the second screen a fade would run into black, so the part draws the band whole. And the second screen is black because the cut keeps whatever was behind a surface in its antialiased edge pixels: black reads as the edge of a dark watch case or widget, where water would fringe it, and the widget's continuous corners against the cut's circular ones leave nothing visible.
  - **Frame 7, 07_Facts.**
    - **The species is the moon jellyfish**, the call this part was left: of the candidates its photograph holds up best at the size the phone draws it, a glowing bell in open water, and its first fact lands in a dozen words: "Jellyfish are over 95% water and have no brain, heart, or bones." The mantis shrimp's colour-vision fact turns out to say it tells colours apart worse than people do, a correction in 248 characters rather than a punchline, and the electric eel's photograph is a brown fish in murky water.
    - **The fact is a second screen.** The entry runs its long description (665 characters) between the photograph and the facts, so a phone scrolled far enough to show a fact has scrolled the photograph away. The phone shows the entry at its top - "Raised 1 time", the photograph, the name, the badges, the quick facts and "Did you know?" - and the test then scrolls the fact whole on screen (`bringWhollyOnScreen`) and captures it as the part.
    - **The card sits over the bottom of the photograph**, just above the name (`pin: "above"` the name, 8 pt up), centred on the screen: a caption for the real animal, covering only the jelly's lower arms. Laid under "Did you know?" first, lines of the description peeked out above and below it whatever its size: a fact's neighbours sit 12 pt from it on the page, so grow the cut more and it takes them in, grow it less and the description shows. Over the photograph it covers no text at all. 8 pt up its bottom edge sits in the black gap above the name; at 16 the photograph's last row showed as a hairline under it, and at 28 a band of photograph did.
    - **Pixel for pixel**, 1221 × 181 px, 1.39 times the phone's size like the set's other pieces, grown by 10 pt across and 9 down (the 9 keeps the paragraph above and the next fact out) on 16 pt corners, the quick-facts card's on the same page. Its words are the app's secondary grey on the page's black, as the entry draws its facts.
  - **The iPad** draws a first pass of each, for part 12: frame 6's widget at 0.8, so it clears the creature, and the watch at 0.55 over the lower right; frame 7's fact lifted out of its own spot pixel for pixel, since an iPad entry has its facts on screen at its top and laying it over the photograph would show it twice. That fact's row hugs its words on one line and is left-aligned, so centred on its spot it overhangs the screen's left edge.
  - **The set, judged** beside Strava's first screenshot (frame 6's reference), Cal AI's `IMG_0634.PNG` and frames 1 to 5, at product-page width: each new frame keeps the set's grammar - one headline, a centred phone, pieces of the app lifted at their own pixels - and frame 6's two pieces are the spec's widget and watch. The waters now run violet, blue, violet, teal, purple, teal and green: frames 6 and 7 carry on the breaks 2 and 4 make in the violet run.
  - **Checked:**
    - `fastlane screenshots test:06,07,08 lang:en-US`, then `test:07` on the final code: every test passes on both devices, 06 in about 45 s a pass, 07 in about 80 s (most of it scrolling the encyclopedia to the jellyfish) and 08 in 11 s, so a pass of the whole suite is now about five minutes. Every region, drawn over its capture, lands on its element on both devices; the watch deck crops to 422 × 514 as before.
    - `npm run render -- --lang en-US` renders the seven frames on both devices and copies the watch frame through; two runs give byte-identical files, and frames 1 to 5 are byte-identical to part 4's. `npm run typecheck` passes, and `npm run check` lists only the eight copy files part 11 writes.
    - The unit suites covering the shipped code this part touched pass, 60 tests: EncyclopediaFeatureTests, SpeciesDetailFeatureTests, MorphDetailFeatureTests, EncyclopediaContentTests, SpeciesPhotoSizingTests, RootFeatureTests, UITestLaunchArgumentTests, CuratedHistorySwitchTests and OnboardingPitchArtTests (`WatchGlanceMockup`), run from the AllTests plan, which builds again. The snapshot suites weren't run, since a run records any baseline it finds missing; the shipped changes are accessibility modifiers and a defaulted parameter, which render nothing new. The app builds in Release.

## Part 6. Slow-motion capture mode in the app

- **Status:** Built.
- **Needs:** nothing.
- **Job:** a DEBUG launch value, `-uitest-time-scale 8`, that runs everything the takes show eight times slower, in step, so the simulator's stalls vanish when the recording is sped back up.
- **Why 8:** tested on 2026-10-03 with a betta completion take cut to 8.8 s at 30 fps. At normal speed it had 34 frozen frames, 4× slower 9, 8× slower 1, and that one was a real pause in the content. The simulator stalls for up to about 170 ms, more than one output frame at 4×. The user watched the 8× result and approved it; that build was thrown away, so these notes are what survives. It was measured on an iPhone simulator only: the iPad draws a bigger screen with more particles and may stall longer, so part 7's gate checks it, and the factor goes up for the iPad if it has to.
- **Build:** everything visible slows by the same factor:
  - the TCA `continuousClock`: a slowed clock installed in `AppLaunch.prepareUITestDependencies`;
  - `MockHealthKitService`'s step ramps, which run on their own `ContinuousClock`;
  - SwiftUI animations: try one root `.transaction { $0.animation = $0.animation?.speed(1 / k) }` first. The test scaled them one by one (the steps bar's legs, the completed header's spring, `TankAuraView`'s animations), so check whatever the root misses, sheets and covers above all, which are hosted apart;
  - UIKit and Core Animation (pushes, presentations): the window's `layer.speed`;
  - SpriteKit: `TankScene`'s update delta and its `speed` (for SKActions), and `TankParticleLayer`'s far-plane clock;
  - **emitters ignore node and scene `speed`** (tested): dilate each one (lifetime × k, birth rate ÷ k, speeds ÷ k, accelerations ÷ k²) before `TankParticleDriver` reads its profile, and divide the driver's pace target by k, or its per-tick normalisation undoes the dilation;
  - anything driven by `TimelineView` or the wall clock (the surface shimmer, the storm flash, `WeatherClock`): scale it, or keep it out of the takes;
  - any timer that bypasses the clock dependency (`Task.sleep`, `DispatchQueue.asyncAfter`, `Timer`) on a screen a take shows.
- **Decided:** DEBUG only; in Release the scale doesn't exist.
- **Done when:** the existing `steps-completion` shot with `-uitest-video-species betta` and `-uitest-time-scale 8` plays everything eight times slower, in step, and a normal launch is unchanged.
- **README to fix:** none.
- **As built:**
  - **Where things live.**
    - **`Sources/SharedUI/TimeScale.swift`** (DEBUG): `TimeScale.factor`, read from `-uitest-time-scale` (`UITestLaunchValue.timeScale`) on a UI-test launch only, since the slowed clock is a UI-test dependency, and 1 for anything but a finite number of at least 1; `TimeScaledClock`, a continuous clock running `factor` times slower; `Animation.timeScaled`; `View.timeScaledAnimations()` and `View.timeScaledWindow()`, each no modifier at all at real time; and `SKEmitterNode.dilate(by:)`.
    - **What slows each thing:**
      - The reducers' timers sleep on `TimeScaledClock`, installed as `continuousClock` in `AppLaunch.prepareUITestDependencies`.
      - The HealthKit mock: `MockHealthKitService.slowDown(by:)`, called there before any seed schedules a climb, stretches a climb's wait, its length and its poll (20 counts a second of slowed time), so the reducer is handed the counts it gets at real time. The video seed's 8 s hold and 3 s climb are 64 s and 24 s of wall time at 8×.
      - SwiftUI: `timeScaledAnimations()` on `TankView` and `GalleryListView`, and the aura's three implicit loops paced where they are declared (`TankAuraView.paced`).
      - UIKit and Core Animation: `timeScaledWindow()` on `RootView`, a probe view that sets its window's `layer.speed`.
      - SpriteKit: `TankScene` and `TankParticleScene` run at `speed = 1 / factor` (the stage-up flourish, the reactions, a burst's lifetime, the storm's falling drops), `TankScene.update(_:)` divides the frame's timestamp by the factor before `frameDelta` clamps it (the swim, the far plane, the rest point's glide), and the particle scene's far-plane drift divides its elapsed time.
      - Emitters: the driver dilates each ambient emitter as it is built, before it reads the profile, and divides the pace target; `TankScene` dilates the stage-up burst and the fart plume once their removal is scheduled in action time (`releaseFartBurst` now returns its plume), and the eel's crackle; `RainCurtain` dilates the wakes and the froth, divides the wakes' per-frame birth rate, and walks the pre-roll through the slowed fall.
      - The weather: `WeatherClock.elapsed(at:)` divides by the factor, and `TankBackgroundView`'s shimmer and lightning read it now rather than their own copy of the sum (shipped code, the same value in Release). The thunder scheduled against them sleeps on the slowed clock, so it keeps in step too.
    - **Left at real time,** since no take shows them: the onboarding tour's and the paywall's creatures (`CreatureShowcaseScene`, the carousel's crackle), and the SwiftUI animations of every sheet, cover and pushed screen. The Release build has none of it.
  - **The root transaction, measured, reversed the plan.** In a standalone SwiftUI app on the iOS 27 simulator (a `TabView`, a `NavigationStack`, a `.linear(duration: 1)` change):
    - A speed `.transaction` above the `TabView`, or on a `NavigationStack(path:)` with destinations, did not slow the screen inside, it took its animations away: every animated change snapped to its end. In the screen's own hosting graph it slowed `withAnimation` and `withTransaction` exactly eight times, 1 s to 8 s.
    - An implicit `.animation(_:value:)` ran 1 s whatever sat above it: it sets its own animation after any modifier above it has run.
    - A sheet presented from the screen and a screen pushed over it ran at 1 s, neither slowed nor snapped, unless their own content carried the modifier, and then at 8 s.
    - The window's `layer.speed` at 1/8 took `UIView.animate` from 1 s to 8 s and left SwiftUI's animations at 1 s, so nothing slows twice. `-UIAnimationDragCoefficient 8` left SwiftUI at 1 s too.
    - So `timeScaledAnimations()` goes on the root of each screen a take shows, never above a container, and the window carries UIKit's.
  - **Checked:**
    - The `steps-completion` shot with `-uitest-video-species betta`, on throwaway iPhone 18 Pro Max and iPad Pro 13-inch (M5) simulators (iOS 27, Dark), recorded with `xcrun simctl io <udid> recordVideo` at real time and at 8×, and on the iPad at 10× too. The slow takes were conformed with `setpts=(PTS-STARTPTS)/k,fps=30` and measured frame by frame against the real-time ones.
      - **Frozen frames** (no change from the frame before, once the tank is up): 113 of 619 at real time on the iPhone, none of 715 at 8×, and none of 695 on a second 8× take.
      - **In step:** the swim's period is 71 frames at real time and 72 at 8×; moving particles cover 1.0 and 0.96 px a frame at half size; the count reaches 40,000 71, 72 and 73 frames after the bar first moves (real time, then the two 8× takes); the stage-up ring is lit for 11 frames in each; the completion header settles in about 12 frames in each; and the aura's sparkles light on the same frames, its burst fading on the same curve. The two 8× takes repeat each other to the frame (the ring 81 frames after the climb starts, the header 118 and 119); at real time the archive came 0.2 s later after its stalls, 43 frames from the ring to the header against 37, about `StageTransition`'s 1.16 s.
      - The window's layer speed read 0.125 under the scale, and the probe was absent at real time (a temporary log, removed).
      - **The iPad needs more than 8.** Its stalls during the take ran to 282 ms (372 ms at real time), and five passed the 267 ms that 8× hides, each a repeated frame after the conform. At 10× the longest was 278 ms, under the 333 ms 10× hides. Part 7 now says so.
    - `xcodebuild test` on the non-snapshot suites of the touched targets, 614 tests passing: TankBackgroundTests (TankParticleDriverTests, StaticParticleParityTests), CreatureSimulationTests, TankTests (StepsBarTravelTests, TankFeatureTests, TankNavigationStackFeatureTests), AppDependenciesTests, RootTests, GalleryTests (GalleryListFeatureTests, GalleryListNavigationStackFeatureTests) and SharedUITests (StormFlashTests, SurfaceShimmerTests, ThunderCueTests, UITestLaunchArgumentTests, ParticleEmitterFactoryTests). No tests added: capture tooling, DEBUG only. The app builds in Debug and Release with no warnings from the changed files.

## Part 7. The take recorder

- **Status:** Built.
- **Needs:** parts 1 and 6.
- **Job:** record any take on the iPhone and iPad simulators with no hands, in slow motion (8× on the iPhone, 10× on the iPad: part 6 measured the iPad's stalls past what 8× hides), and conform it to clean 30 fps footage.
- **Build,** in the studio, which fastlane will call (part 13), except the marks and the clap, which are the app's (capture mode only):
  - **Self-driving takes,** launched with `xcrun simctl launch --terminate-running-process <udid> app.rjlabs.pixfin.dev <arguments>`: the seed, the time scale, and `VideoLocale`'s language and region pair. No XCUITest: nothing gets tapped, and the accessibility loader is the one thing that times out in headless runs.
  - **The simulators:** the Snapfile's iPhone and iPad, each booted; Dark (`xcrun simctl ui <udid> appearance dark`; part 2 found that on iOS 27 it reaches apps only after the simulator reboots, and part 6 found `simctl ui` refuses a shut-down simulator, so set it once booted and reboot); the status bar overridden (`xcrun simctl status_bar <udid> override --time 9:41 --batteryState charged --batteryLevel 100 --wifiBars 3 --cellularBars 4`); the Debug build installed (`xcrun simctl install`; fastlane builds it from part 13, a path will do here). Xcode 27 has no Simulator app, so the simulators run headless.
  - **Recording:** `xcrun devicectl device capture screen-record --device <udid> --destination <file> --duration <s>` works on simulators (1320 × 2868 on the iPhone, 2064 × 2752 on the iPad, up to 120 fps; the user's iPhone 14 Pro Max refuses it). `xcrun simctl io <udid> recordVideo` is the fallback. `simctl`'s screenshots draw the Dynamic Island, where XCUITest's leave it out (part 2), so check whether a recording carries it.
    - Part 6 recorded with `recordVideo` on booted headless iOS 27 simulators: it writes a frame only when the screen changes, about 60 a second over moving water, at the screen's own size, and its frames carry the Dynamic Island. A take's first frames can carry stray timestamps (0 s, 5.5 s, then a 27.6 s jump on one take), which the clap makes harmless.
  - **Marks:** in capture mode the app writes the moments the edit cuts on (launch, a stage-up starting, the completion, the cheer, the scroll) with wall-clock times into its own container, which the recorder reads through `xcrun simctl get_app_container`. A clap anchors them: the app opens on one solid-colour frame, logged as the first mark, and the recorder finds that frame in the video; every other mark is measured from it, so launch latency doesn't matter.
  - **Conform:** `setpts=(PTS-STARTPTS)/k` with the take's factor, then `fps=30`, at full resolution for the edit.
  - **A stall gate:** the water always moves, so a repeated frame in a tank shot is a stall. A take with one fails and is recorded again, up to a limit, and the run names the take and the time. Part 6 read stalls off the recording's own frame timestamps (`ffprobe -show_entries frame=pts_time`): a stall is a gap between them, and one longer than the factor times 33.3 ms is a repeated frame after the conform. A picture diff flagged slow-but-moving iPad frames as stills.
  - `fastlane/takes/` goes into `.gitignore`.
  - The recorder is a command beside `render` in `marketing/studio/cli/main.ts` (part 1), taking the same `--lang` and `--device` selectors.
- **Done when:** the betta completion take records and conforms for en-US on both devices, passes the gate, and has its marks.
- **README to fix:** none.
- **As built:**
  - **Where things live.**
    - **The recorder:** `npm run record -- [--lang ...] [--device ...] [--take ...]` (`node cli/main.ts record`), in `marketing/studio/cli/record.ts`, with `cli/simulator.ts` (the Snapfile's simulators, through simctl, and the two screen recorders), `cli/footage.ts` (ffprobe and ffmpeg: the clap, the gaps between frames, the conform) and `cli/app.ts` (what it reads out of the app's sources). With no `--device` it records every deck with a preview. `--app` is the Debug simulator build, by default `build/takes/Build/Products/Debug-iphonesimulator/Pixfin.app`, where `xcodebuild -workspace RJLabs.iOS.Pixfin.xcworkspace -scheme Pixfin -configuration Debug -destination 'generic/platform=iOS Simulator' -derivedDataPath build/takes build` leaves it (three minutes from nothing, under one after a change); `--attempts N` (default 3) and `--out` (default `fastlane/takes`) are the others.
    - **The takes:** `marketing/studio/src/takes.ts`, which imports nothing, so part 9's bundle can read it too. `TAKES` gives each take a name, its launch values keyed by the app's own launch keys without their dash, and the mark it runs until with how many seconds of the take run on past it; `TAKE_LAUNCH` is what every take launches with (a UI-test run, past the tour, premium, recorded); `RecordedTake` is the marks file's shape. One take so far, `bubbles-complete`: the `steps-completion` shot with the betta, until `complete` and 12 s on. `npm run check` reads every take against the app's sources: each key a `UITestLaunchArgument` or `UITestLaunchValue` raw value, the shot a `VideoShot` case, the mark a `TakeMark` case.
    - **The time scale** is `devices.json`'s `decks.<deck>.preview.timeScale`, 8 on the iPhone and 10 on the iPad, passed as `-uitest-time-scale`. The language and region are `VideoLocale`'s, read out of `UITestLaunchArgument.swift` for a Snapfile locale by its code or its language half.
    - **The app's side**, DEBUG, and only on a launch carrying `-uitest-record-take` (`UITestLaunchArgument.recordTake`) under `-uitest-run`: `Sources/SharedUI/TakeMarks.swift` holds `TakeMark` (`clap`, `launch`, `stageUp`, `complete`, `cheer`), `TakeMarks.record(_:detail:)`, which rewrites `Library/Caches/take-marks.json` in the app's container whole, atomically, at every mark, with the language, region and time scale the app ran with beside them, and `View.takeClap()`, which `RootView` carries. Each mark is written where it happens on screen, never in a reducer: the stage-up where `TankScene` starts the flourish for a new sprite (the completion bloom replays the flourish at the stage the creature already has, which is no stage-up), the completion where `CompletedTankContent` appears, the cheer where `TankView` sees the cheered day change. The betta is "Bubbles" in `VideoShot.creatureName(for:)`.
  - **What a run leaves**, ignored and regenerable (`fastlane/takes` is in `.gitignore`):

    ```
    fastlane/takes/<locale>/<deck>/<take>.mp4    the take, from the first frame after the clap
    fastlane/takes/<locale>/<deck>/<take>.json   its marks, in seconds of the take
    fastlane/takes/.raw/                         a recording while it's processed, kept only when a take fails
    ```

    The take is H.264 at the simulator's own screen size (1320 × 2868, 2064 × 2752), 30 fps, CRF 14. Its marks:

    ```json
    { "take": "bubbles-complete", "locale": "en-US", "deck": "iPhone", "size": [1320, 2868], "fps": 30, "duration": 23.933,
      "timeScale": 8,
      "marks": [{ "mark": "launch", "time": 0 }, { "mark": "stageUp", "time": 10.775, "detail": "mature" }, { "mark": "complete", "time": 11.948 }] }
    ```
  - **A run, device by device:** the Snapfile's simulator whose device family is the deck's name, booted if it isn't (and shut down again at the end), Dark (set, and rebooted, only if it isn't), its status bar at 9:41 (cleared at the end), the app installed, and the app launched once unfilmed and closed. **That warm-up launch matters:** the first `simctl launch` after a boot took about 40 s to return, and filmed it was 40 s of home screen at the head of every first take, with a simulator still busy starting up under it. Then, take by take: the marks file deleted from the app's container, the screen filmed, and the app launched with `simctl launch --terminate-running-process`, the take's launch values, the time scale and the locale's pair. The recorder reads the marks as they come until the `until` mark has passed and `after` seconds of the take past it, and fails at once if the app quits (a simulator's app is the Mac's own process), if no clap comes down within a minute, or if the `until` mark misses the take's `limit` (60 s).
  - **The clap is magenta, and the take is timed from its end, not its start.** Its start is the app's first frame, which reached the screen 0.7 s after its view was built on the iPhone and about 3 s after on the iPad. Its end is a change in a running app, on screen within a frame. So the app writes `launch` as it brings the clap down, the recorder finds the first frame after a run of clap frames (showinfo's mean and spread over the screen's middle half, clear of the status bar, the island and the home indicator: about 78, 215, 230 in BT.709's video range, spread 0), and that frame is the take's time 0. Every other mark is measured from there: its wall-clock difference from `launch`, over the time scale.
    - **It stays up until the app has drawn 2 s of frames steadily** (a display link, no pause between frames over 0.25 s), never for a time counted from the launch. Counted from its view's task, and then from the scene turning active, it came down unseen on the iPad: the launch screen stays until the app's first frame is drawn, and the tank's first frame there came over 2 s after the scene was active, so a recording held no clap at all, or 50 ms of one fading in.
    - **The marks land within a quarter of a frame.** In three takes the stage-up's glow ring is first drawn in frames 328, 325 and 323, against `stageUp` marks at frames 327.8, 324.9 and 323.25, and the finished screen's first frame is the one the `complete` mark falls in. Both clocks are the Mac's, the marks' wall clock and the recorder's frame times; what is left is a frame of drawing either side and the recorder's timestamps, a few milliseconds of the take at 8× or 10×.
  - **The recorders:** devicectl, and simctl's `recordVideo` when devicectl won't start. Both write a frame whenever the screen changes, at its own size. Four things found:
    - **devicectl buffers what it prints** when its output isn't a terminal, so its "Recording started" arrives only when it stops. It runs with `NSUnbufferedIO=YES`.
    - **A simulator's screen takes one recording at a time.** While a simulator panel held the iPad's (the Claude app's), devicectl waited without a word and simctl said "Host recording is already in progress". devicectl gets 10 s to start, then simctl; when neither can, the recorder shuts the simulator down, which lets the screen go, boots it again and tries once more.
    - **simctl's recorder fell behind on the iPad:** a 250 s recording came out 122 s long. devicectl wrote the iPad's whole takes (about 1.2 GB of raw for four minutes). The gate reports a recording that stops short as that, not as a stall, and records again.
    - **Both carry the Dynamic Island**, whatever the mask policy (`--mask=ignored`, devicectl's default `ignored`): SpringBoard draws it into the simulator's screen. XCUITest's screenshots leave it out (part 2), so the iPhone takes have it and the screenshots don't. The iPad takes carry what part 2 found in the iPad captures: "Pixfin Dev" and the real date in the status bar. Both show the time as 09:41, as the screenshots do: the simulators take the Mac's 24-hour region.
  - **The colour is relabelled, not converted.** Both recorders tag the video Display P3, but its values are sRGB's: decoded plainly, the steps bar's mint reads 172, 253, 214 where the screenshot capture of the same screen has 173, 255, 216, and the clap comes out at sRGB magenta's exact values. Converting from P3 would oversaturate every take, so the take is tagged as what its values are, sRGB's transfer in BT.709's primaries, the screenshots' colour.
  - **The stall gate** reads the recording's own frame times (ffprobe's packet times, nothing decoded) from the clap's end to the take's end, and fails an attempt on any gap longer than the time scale times 33.3 ms. It records again up to `--attempts`, then fails the run naming the take, the gap and where in the take it fell, and keeps the raw. The run also refuses a take whose app says it ran at another time scale, or in another language or region, than asked.
  - **The iPad keeps 10×, with less room than the iPhone.** Its longest gap in four takes at 10× was 323, 275, 265 and 247 ms, against the 333 ms 10× hides (part 6 saw 278), in the climb and on the finished screen; the 323 ms came from the first take after a fresh boot, before the warm-up launch. The iPhone's longest at 8× was 187, 192 and 177 ms of 267. A gap over the limit costs one recording again, so 10× stays; if parts 8 or 11 see the iPad record takes again often, raise its `timeScale` in `devices.json` (12× hides 400 ms, for a fifth more recording).
  - **Checked:**
    - `npm run record -- --lang en-US`, from both simulators shut down: both takes on the first attempt. iPhone 24.03 s, stage-up at 10.74 s, complete at 11.92 s, longest gap 192 ms, recorded in 201 s and conformed in 25 s; iPad 24.00 s, 10.83 s, 12.00 s, 275 ms, 252 s and 33 s; about ten and a half minutes of work with the two warm-ups, and both simulators left shut down. (The command took 13: a stop timer held it open for its last two and a half, which no longer happens, checked on its own.) An iPhone-only run after it recorded the take again, 23.93 s with its longest gap 177 ms, and that is the iPhone take on disk. No frame of either take repeats the one before it, and each starts on the app, not the clap.
    - Watched frame by frame around each mark on both devices, and across each take: Bubbles on Day 5 climbing from 35,000, the bar stopping at 40,000 for the stage-up, "Day 5 · Mature", then "Tank complete!", 5 days and 40,000 steps, and the finished tank to the end.
    - The app reports exactly `VideoLocale`'s language and region for zh-Hans, zh-Hant, pt and ja.
    - `npm run typecheck` passes, and `npm run check` lists only the eight copy files part 11 writes. The app builds in Debug and Release with no warnings, and the unit tests of the targets touched pass, 332 of them, from the AllTests plan: UITestLaunchArgumentTests, RootTests, CreatureSimulationTests, and TankTests' TankFeatureTests, StepsBarTravelTests and TankNavigationStackFeatureTests. No tests added: capture tooling, DEBUG only.

## Part 8. The takes

- **Status:** Built.
- **Needs:** parts 2 and 7.
- **Job:** the takes the previews need, recorded for en-US on both devices. Each is a `VideoShot` with launch values; the star is Bubbles the betta unless noted.

| Take                 | Seed                                                                             | Covers                                   |
| -------------------- | -------------------------------------------------------------------------------- | ---------------------------------------- |
| `bubbles-complete`   | Day 5, steps 35,000 of 40,000, then the climb to 40,000                          | 0:00-7.2, and its calm end for 19.2-24.0 |
| `bubbles-day3`       | Day 3, steps just under 20,000, today just under its goal; one walk crosses both | 7.2-12.0                                 |
| `stage-up-<species>` | Three of them: each creature a little short of its biggest line                  | 12.0-15.6                                |
| `gallery-12`         | The Gallery at 12 of 32 (`-uitest-screenshot-collect`), scrolled by the app      | 15.6-19.2                                |

- **Build:**
  - **A take is an entry in `TAKES`** (`marketing/studio/src/takes.ts`, part 7): its launch values, keyed by the app's own launch keys, and the mark it runs until with how many seconds run on past it. `bubbles-complete` is there already, the `steps-completion` shot with the betta, who is "Bubbles" in `VideoShot.creatureName(for:)`: Day 5, 35,000 climbing to 40,000. Its seed is the hand-recorded TikTok take's, though, which holds still for 8 s before the climb so a person can start a screen recording: at 8× that is over a minute of recording the preview never uses (80 s at 10×). The recorder films from before the launch, so a take needs only a beat before its action: shorten the hold for these takes, and for the new ones.
  - `bubbles-day3` needs the goal cheer, which the takes switch off today: on for this take only. The cheer waits for the bar to rest and the stage-up to finish (README Features §3.7.3), which is the order the script wants. Its days before today can come from `MockHealthKitService.setWalks(_:)` (part 4), which seeds walking dated day by day, where every other write to the mock is dated now. Its mark, `cheer`, is written already, where `TankView` sees the cheered day change (part 7).
  - The Gallery scrolls itself in capture mode, since an XCUITest swipe runs at real speed and can't be slowed. The iPad shows about eight columns, so check its scroll still has somewhere to go. On the iPhone the first screen holds the header, Freshwater and the Amazon's first row. Drive the scroll on the reducer's clock or with `withAnimation`: `GalleryListView` carries `timeScaledAnimations()` (part 6), so a transaction's animation slows there. Check that whatever else the scroll uses slows too.
  - **Marks** (part 7): the app writes `launch`, `stageUp` (with the stage), `complete` and `cheer` itself. The scroll's mark is new: a `TakeMark.scroll` case in `Sources/SharedUI/TakeMarks.swift`, recorded where the Gallery starts scrolling, on screen rather than in a reducer, as the others are. The stall gate assumes the screen always moves, which the Gallery's Open Water does.
- **Left to this part:** the three creatures, picked from their sprites for the biggest change across one line.
- **Done when:** all six takes record and pass the gate for en-US on both devices.
- **README to fix:** none.
- **As built:**
  - **Where things live.**
    - **The takes:** six in `TAKES` (`marketing/studio/src/takes.ts`): `bubbles-complete`, `bubbles-day3`, `stage-up-poison-frog`, `stage-up-giant-squid`, `stage-up-genji-firefly` and `gallery-12`. Five of them launch their walk with `WALK_AT_ONCE`, beside the table: two seconds from the launch, then the whole walk in one delivery. `bubbles-day3` launches with a three-second climb instead.
    - **The launch values**, in `Sources/SharedUI/UITestLaunchArgument.swift`, read by `AppLaunch.seedVideoStateIfRequested`:
      - `UITestLaunchValue.videoHold` (`-uitest-video-hold`): seconds of the take from the launch before the walk arrives, 8 when absent.
      - `.videoClimb` (`-uitest-video-climb`): seconds the walk takes to arrive, eased at both ends, 0 for one delivery and 3 when absent. The defaults are the hand-recorded TikTok take's, which passes neither.
      - `.videoJourney` (`-uitest-video-journey`): another journey of the species' own theme.
    - **The shots,** beside the TikTok's two: `VideoShot.stepsGoal` (`steps-goal`, `bubbles-day3`'s), with `AppLaunch.GoalWalk` holding its numbers, and `.galleryScroll` (`gallery-scroll`, `gallery-12`'s). `VideoShot` also has:
      - `launched`, the shot the launch names;
      - `seatsTank`, false only for the Gallery's;
      - `cheersDailyWalk`, true only for `steps-goal`, which `TankFeature.cheerDailyWalkIfDue` reads to let the cheer play;
      - `galleryScrollHold` (1 s) and `galleryScrollSeconds` (6 s).
    - **The HealthKit mock** (`MockHealthKitService`, DEBUG where new):
      - A climb used to replace every batch the mock had walked with one dated now (`setSteps`). It now walks on top of them, so a seed's dated week survives the climb.
      - The stream yields the steps since its own start date, which leaves out days dated before the tank.
      - `usesCuratedHistory` leaves out `steps-goal`, and `CuratedHistorySwitchTests` says so.
      - `climbProgress(atTimeFraction:)` exposes the climb's curve, and `curatedWeekAverage` the curated week's daily average.
    - **The Gallery's scroll:** `View.scrollsByItself(_:after:over:)` in `Sources/SharedUI/TakeScroll.swift`. `GalleryListView` carries it on its scroll view's content, and `AppFeature.State.init` opens on the Gallery tab for `gallery-scroll`. `TakeMark.scroll` and `TakeMarks.launchedAt` are in `TakeMarks.swift`.
  - **The walk arrives at once, two seconds in.** The hold counts from the launch, where the mock schedules the walk, and the launch brings the clap down 0.3 to 0.5 s of the take after it, so the walk lands about 1.7 s into every take: a beat of the tank at rest. Delivered whole, it leaves the steps bar to travel at its own pace, two seconds a growth segment, the way a walk taken away from the app arrives on a return. That is the script's opening exactly. 35,000 to 40,000 is half of one of Bubbles' 10,000-step segments, so the bar fills over the first second and stops at its line, the stage-up starts at 1.0, and "Tank complete!" comes at 2.2. The TikTok's eased three-second climb would have filled it over three seconds, ending in a crawl. The old eight-second hold also cost 64 s of recording on the iPhone and 80 s on the iPad before anything happened.
  - **`bubbles-day3` climbs, so the order is the script's.** Today's walk under the bar is read afresh on every step delivery, while the bar travels at its own pace and waits at its line for the stage-up. A walk delivered at once would close today's ring before the bar had even reached 20,000. So the walk is counted up over three seconds and both crossings are placed along it: 20,000 at three tenths of its time, and today's goal at five sixths.
    - **The numbers** (`GoalWalk`, from the first tank's budget and the betta's ladder): Day 3 from half past eight two days ago, as the screenshots' tank started. The tank climbs from 19,352 to 22,352, a walk of three tenths of a segment. Today climbs from 5,122 to 8,122 against a goal of 7,900, set by a dated week averaging 7,400: five days before the tank and its own two.
    - **Why that goal:** it is the least that keeps the line under the bar off weekdays. It reads "...reaches the next stage today." until the bar passes 20,000, then "...reaches the next stage tomorrow." A weekday would date the take, as the screenshots avoid. From the line until the goal is met, what is left to the next line once today's goal is walked stays the same at every count: a segment, plus the climb before the line, less the climb before the goal, 7,870 steps. A goal under that would leave more than a day's walking after today, and the line would name a weekday for that whole stretch.
    - **Why not "just under its goal",** as the table has it: that is the goal from two thirds of the way, so the ring sweeps closed rather than ticking over.
    - **Measured on the iPhone take:** the climb starts at 1.62 s. The bar reaches 20,000 and the stage-up starts at 2.87, 1.25 s in, since the bar's first leg spends its half-second floor on the climb's first few steps. The bar holds at the line while today's count runs on. "Goal met" lands at about 4.12, 2.5 s in. The bar catches up and comes to rest, and Bubbles loops at 4.50, 2.88 s in. The script has 1.1, 2.6 and 3.3 s after 7.2. The loop comes straight after the ring, since the climb's slow tail lets the bar catch up between deliveries.
  - **The three creatures, the call this part was left,** from every species' ladder laid side by side (all 32, stage by stage):
    - **The poison frog's four-limb tadpole to froglet:** a beige tadpole becomes a black, orange and turquoise frog. The catalog's biggest change across one line, in shape and colour both.
    - **The genji firefly's pupa to the winged adult:** the next biggest. Its last line, so it takes `steps-completion` and its tank completes about 1.17 s after the flourish starts (the `complete` mark).
    - **The giant squid's clear juvenile to the red sub-adult.** It is the third in place of the sea pig, the brief's other candidate, whose biggest line takes a pale larva to a pale pink animal: less of a change, and its moment reads less at a glance.
    - **Why these three:** none is a fish, since Bubbles is the preview's fish, and they are three biomes and three animal groups. Each tank is a different water, and none is Bubbles' violet: the Amazon's flooded-forest green, the deep sea's navy descent, and firefly dusk's purple with its rising fireflies.
    - **Firefly dusk, not dragon gate:** the firefly launches with `-uitest-video-journey firefly-dusk`. Satoyama's default, dragon gate, is an olive green that would sit beside the frog's green, and firefly dusk is the firefly's own scene.
    - **Rejected after the sheets:** the fish whose biggest change comes close (the blue tang's clear larva to blue, the clownfish's pale fry to orange, the koi's yellow chigyo to red and white), since Bubbles is the preview's fish, and the sea pig.
  - **The morph shot walks on past its line.** It used to stop exactly on its line, which left the line under the bar naming a weekday: "Mango finishes growing by Monday." It now walks on to within a day's goal of the next line, so the line says "tomorrow", and never as far as that next line. The goal is the curated week's 6,400, which the shot reads. For the frog that is 30,000 to 33,600 across 32,000; for the squid, 23,334 to 33,600 across 26,667, stopping without a wait at the scenery line at 32,000. The bar sets off again once the flourish has played. The firefly and Bubbles say "tomorrow" without it, since their last line ends the line under the bar.
  - **The Gallery scrolls itself, frame by frame on the take's own time.** A display link puts the scroll view where an eased curve says it is by now, counting the curve in seconds of the take. So it runs at the time scale by construction, with nothing animated to find and slow, and a stalled frame is followed by one in the right place. It starts 1 s after the clap comes down (`TakeMarks.launchedAt`) and takes 6 s, writing `scroll` on its first frame, which falls at 1.00 in both takes.
    - **On the iPhone** it runs from the header to the Deep Sea's last row, about 1,890 pt. The per-frame shift, read off the take, is a clean ease peaking at 48 px a frame, 480 pt/s.
    - **The iPad has little to scroll,** as feared. Its eight columns put the whole collection on one screen, so the scroll moves about 70 pt: it collapses the large title and brings the Deep Sea row whole on screen. Its 3.6 s in the preview show all 32 at once, settling, which tells the collection better than a scroll would.
  - **What the run left,** in `fastlane/takes/en-US/{iPhone,iPad}/` (ignored), every take passing the gate on its first attempt. Times are seconds of the take; gaps are ms of recording, against the 267 that 8× hides and the 333 of 10×.

    | Take                     | Length (iPhone / iPad) | Marks, iPhone                      | Marks, iPad                        | Longest gap (iPhone / iPad) |
    | ------------------------ | ---------------------: | ---------------------------------- | ---------------------------------- | --------------------------: |
    | `bubbles-complete`       |          15.90 / 15.87 | stageUp 2.71 mature, complete 3.88 | stageUp 2.70 mature, complete 3.87 |                   185 / 263 |
    | `bubbles-day3`           |            7.50 / 7.50 | stageUp 2.87 juvenile, cheer 4.50  | stageUp 2.86 juvenile, cheer 4.50  |                   157 / 257 |
    | `stage-up-poison-frog`   |            5.30 / 5.23 | stageUp 2.19 froglet               | stageUp 2.24 froglet               |                   168 / 253 |
    | `stage-up-giant-squid`   |            5.30 / 5.23 | stageUp 2.19 sub-adult             | stageUp 2.24 sub-adult             |                   198 / 258 |
    | `stage-up-genji-firefly` |            5.77 / 5.70 | stageUp 2.74 adult, complete 3.92  | stageUp 2.71 adult, complete 3.88  |                   175 / 272 |
    | `gallery-12`             |            8.00 / 8.00 | scroll 1.00                        | scroll 1.00                        |                     57 / 28 |

    Every take also has `launch` at 0.
  - **The run** (`npm run record -- --lang en-US`, from both simulators shut down) took about 9 minutes on the iPhone and 12 on the iPad, each with its minute of booting and warming up, and left both shut down. The iPad's first take hit the screen being held: devicectl hadn't started after 10 s, and simctl said "Host recording is already in progress". The recorder's fallback rebooted the iPad and the take recorded on its first attempt.
  - **Checked:**
    - Each take watched frame by frame around its marks and across its length on both devices.
    - `bubbles-complete`: Bubbles at rest on Day 5, the walk landing, the bar climbing to 40,000 as "Day 5 · Mature" comes in, the stage-up, then "Tank complete!" with 5 days and 40,000 steps, and the finished tank to the end.
    - `bubbles-day3`: as measured above.
    - The three stage-ups: each flourish over its own water.
    - The Gallery's scroll from its header, 12 of 32, to its last row.
    - The line under the bar never names a weekday in any take.
    - Before the takes, each new shot was run once at real time on the iPhone (frog, squid, firefly, the goal walk and the Gallery's scroll) to check what it draws.
    - `npm run typecheck` passes, and `npm run check` lists only the eight copy files part 11 writes. The app builds in Debug and Release.
    - The unit tests of the targets touched, from the AllTests plan, pass, 363 of them: AppDependenciesTests (120, with the new `CuratedHistorySwitchTests` case for `steps-goal`), RootTests (8), TankTests' TankFeatureTests, StepsBarTravelTests and TankNavigationStackFeatureTests (195), GalleryTests' GalleryListFeatureTests and GalleryListNavigationStackFeatureTests (34), and SharedUITests' UITestLaunchArgumentTests (6). The snapshot suites weren't run.
    - **AppRootTests has four failing tests (81 of 85 pass), all in code this part didn't change:**
      - two in `CloudSyncFeatureTests`, whose state carries the cloud's gallery record before the test expects it;
      - `WatchSyncFeatureTests`' "a change to today's walk distributes a snapshot carrying it";
      - `AppFeatureTests`' "a gate that shuts over another tab's sheet...", whose strict `skipReceivedActions()` finds nothing to skip for five of its six sheets.

      The first three fail the same way when their suites run alone. The one change in AppRoot, `AppFeature.State.init` opening on the Gallery, is DEBUG and needs `-uitest-video-shot gallery-scroll`, which no test passes.
    - No other tests added: capture tooling, DEBUG only.

## Part 9. The previews, silent

- **Status:** Built.
- **Needs:** parts 3 and 8.
- **Job:** the two 24 s previews for en-US, the iPhone's and the iPad's, from each device's takes, cut on their marks.
- **Build:**
  - One timeline, rendered twice at 30 fps, 720 frames, following the script: 886 × 1920 for the iPhone, which its 1320 × 2868 takes fill with a few rows to spare, and 1200 × 1600 for the iPad, the same 3:4 as its 2064 × 2752 takes, so they scale with no crop.
  - Captions in the screenshot headline's style (part 3), placed shot by shot and device by device clear of the app's own text and the creature, readable over moving water.
  - Render: H.264 High, yuv420p, BT.709, constant 30 fps, 10-12 Mbps; stereo AAC at 256 kbps and 48 kHz, silent until part 10 (Remotion's `enforceAudioTrack`).
  - Part 1 left the pieces to build on: each device's preview size and set in `devices.json` (`decks.<deck>.preview`), the caption ids in `src/designs.ts` (`PREVIEW_CAPTIONS`, which every copy file carries), and the CLI's selectors, which gain the preview's.
  - **The takes** (part 7): `fastlane/takes/<locale>/<deck>/<take>.mp4`, at the simulator's own size and 30 fps, time 0 the first frame after the clap, tagged sRGB in BT.709's primaries; beside each, `<take>.json` (`RecordedTake` in `src/takes.ts`) gives every mark in seconds of the take. They reach the bundle the way captures do, hard-linked into the stage (part 1). The iPhone takes carry the Dynamic Island, where the screenshots don't, and the iPad's status bar carries "Pixfin Dev" and the recording's date (part 7's As built): a caption at the top of the frame meets both.
  - **The six takes** are part 8's, with every mark measured in its As built. What they give the cut:
    - **0:00 is `bubbles-complete`'s walk landing,** a second before its `stageUp`. The bar travels to 40,000 at its own pace and stops at 1.0, and "Tank complete!" is its `complete` mark, 1.17 s after the stage-up starts.
    - **19.2-24.0, Bubbles in the finished tank,** comes from the same take, which runs 12 s past `complete`.
    - **`bubbles-day3`'s climb starts about 1.25 s before its `stageUp`.** "Goal met" lands about 0.4 s before its `cheer`, and the cheer is the loop-the-loop.
    - **Each stage-up's 1.2 s starts at its `stageUp` mark,** the flourish starting. The firefly's tank completes at its `complete` mark, 1.17 s later, so its clip ends there.
    - **The Gallery's scroll starts at its `scroll` mark,** 1.0 s in. On the iPad the whole collection is on screen and the scroll moves only about 70 pt.
  - Checks before anything ships: 15-30 s, 886 × 1920 or 1200 × 1600, at most 30 fps, a stereo audio track, under 500 MB. deliver only warns and skips a preview that fails these, so the studio fails loudly instead.
- **Done when:** both en-US previews render and pass the checks, and the part has watched them, frame by frame where the motion matters, and judged them against the script, with the reasoning in As built.
- **README to fix:** none.
- **As built:**
  - **Where things live,** all in `marketing/studio/`.
    - **The cut, as data:** `src/timeline.ts`. `PREVIEW_SHOTS` gives each shot its take, where it starts in the preview, and the moment of the take it starts from: a mark, moved by an offset in seconds of the take. `PREVIEW_CAPTION_CUES` gives each caption its start, its end and its place, each a time of the preview or a mark of a shot's take. Beside them, `PREVIEW_FPS` (30), `PREVIEW_SECONDS` (24) and `PREVIEW_POSTER_SECONDS` (2.4). Nothing in it is a time that holds for one recording: the command line resolves every moment against each take's own marks file, device by device and locale by locale.
    - **The resolver and the checks:** `cli/preview.ts`.
      - `resolvePreview` turns the timeline into frames for one locale's deck: which frame of its take each shot starts on, and which frames of the preview each caption shows on. A take that is missing, at another frame rate, short of a mark or too short for its shot fails, naming it.
      - `timelineProblems` checks the timeline itself against the takes and the marks the app writes; `npm run check` runs it.
      - `previewProblems` reads a rendered preview with ffprobe for everything App Store Connect would refuse, and more: 15-30 s, the deck's size, H.264 High at level 4.0 or under, yuv420p, a constant 30 fps and 720 frames, 10-12 Mbps, one stereo AAC track at 44.1 or 48 kHz, under 500 MB, and the takes' colour tags. A render writes each preview beside its name and moves it into place only once it passes.
    - **The composition:** `src/preview/Preview.tsx` plays the shots full screen with hard cuts, and `src/preview/Captions.tsx` draws the captions. The display type the screenshots' headlines and the captions share moved into `src/typography.tsx`, and the screenshots render byte for byte as before.
    - **The command line:**
      - `npm run render` renders the previews with the screenshots, into `out/previews/<locale>/<set>-01_Preview.mp4`. `--previews-out` moves them and `--takes` reads the takes from elsewhere.
      - `--frame preview` names the preview alone, and a frame query names no preview.
      - `npm run studio` stages the previews too, under Previews / <locale> in the sidebar.
    - **The encode:** `PREVIEW_ENCODE` and `appStoreEncode` in `cli/render.ts`.
  - **The cut,** resolved against part 8's takes. Every shot starts at its time in the script.

    | Preview   | Shot       | Take                     | Starts                                           | Take frames, iPhone / iPad |
    | --------- | ---------- | ------------------------ | ------------------------------------------------ | -------------------------: |
    | 0.0-7.2   | `walk`     | `bubbles-complete`       | 1.0 s before `stageUp`                           |            51-266 / 51-266 |
    | 7.2-12.0  | `dayThree` | `bubbles-day3`           | 1.3 s before `stageUp`                           |            47-190 / 47-190 |
    | 12.0-13.2 | `frog`     | `stage-up-poison-frog`   | 0.2 s before `stageUp`                           |              60-95 / 61-96 |
    | 13.2-14.4 | `squid`    | `stage-up-giant-squid`   | 0.2 s before `stageUp`                           |              60-95 / 61-96 |
    | 14.4-15.6 | `firefly`  | `stage-up-genji-firefly` | 0.2 s before `stageUp`, ending before `complete` |            76-111 / 75-110 |
    | 15.6-19.2 | `gallery`  | `gallery-12`             | 0.2 s before `scroll`                            |            24-131 / 24-131 |
    | 19.2-24.0 | `finished` | `bubbles-complete`       | 7.0 s after `complete`                           |          327-470 / 326-469 |

    - **The opening** starts a second before the stage-up, so the walk lands and the bar travels to 40,000 under the first frame. The stage-up starts at 1.0 (on the iPhone two frames sooner, below) and "Tank complete!" comes in at 2.1 on the iPhone and 2.17 on the iPad, and the shot runs on through the celebration to the cut at 7.2.
    - **Day 3** starts 1.3 s before its stage-up, as the count starts to climb. The bar stops at 20,000 and the stage-up starts at 8.5, "Goal met" comes in at 9.8, the script's time, and Bubbles loops at 10.1.
    - **The three stage-ups** start 0.2 s before their marks: six frames of the creature as it was, so the change reads, and room for a mark that lands late (below). The firefly's shot is held to end before its `complete`, so it never shows the tank completing. As recorded it ends six frames short of it anyway, so that is only a guard.
    - **The Gallery** starts 0.2 s before it scrolls, on its header at 12 of 32, still for a beat.
    - **The end** plays `bubbles-complete` again, from seven seconds after it completed: the glow has gone, and Bubbles swims calmly in the finished tank to the take's end.
  - **The captions.**
    - **The copy,** en-US: "You walked.", "It **grew up.**", "A new stage / **every few days**", "Hit today's goal. / **It celebrates.**" and "**32 creatures** / to raise". "Walk more. / Grow a companion." is quoted from the tour (`Onboarding.Concept.Tank.Headline`) with its own line break. Like the screenshots' headlines, the captions carry their line breaks and highlights in the copy. One line each made the long captions set the shared size so small that the short ones looked lost, and two lines read as headlines, as the screenshots' do. The gold highlight sits on the payoff phrase, as on the screenshots.
    - **When,** in the script's order:
      - "You walked." is whole from the first frame, since the preview autoplays muted, until the stage-up at 1.0.
      - "It grew up." runs from the stage-up until 0.15 s before the `complete` mark, fading over four frames. The finished screen's header comes in where it sits, so it is gone two frames before the header on the iPhone and four on the iPad.
      - Nothing over the celebration, which says it itself.
      - "A new stage every few days" runs from the cut at 7.2 to "Goal met" at 9.8. The ring closing has no mark of its own, so `GOAL_MET` puts it a third of a second before the `cheer` mark, measured frame by frame: take frames 125 on the iPhone and 126 on the iPad, with the cheers at 135. The caption changes on the frame the count passes the goal, 7,889 then 7,931 of 7,900.
      - "Hit today's goal. It celebrates." runs from 9.8 to the cut at 12.0.
      - "32 creatures to raise" holds across the three stage-ups and their cuts, 12.0 to 15.6.
      - Nothing over the Gallery, whose header says 12 of 32.
      - "Walk more. Grow a companion." runs from 19.2 to the end.
    - **Where:** each screen has one band clear of the app's words and the creature, measured off the takes as shares of the frame's height (`CAPTION_LAYOUTS`).
      - On the growing tank, the band runs from under the day line ("Day 5 · Sub-adult" ends at 0.14 on the iPhone and 0.11 on the iPad) to above the tallest creature the takes show, the giant squid's upright juvenile and the firefly's spread wings (from 0.32 and 0.34). That is 0.155-0.31 on the iPhone and 0.13-0.32 on the iPad.
      - On the finished tank, the band runs from under "Your betta has fully matured." (0.22 and 0.17) to above the grown betta wherever it swims (0.40 and 0.35 at its highest): 0.25-0.38 and 0.2-0.34.
      - One band per screen, so "32 creatures to raise" stays put across the stage-ups' cuts while the creatures change under it.
      - The end card went under the betta first, and on the iPhone it sat a hair above the stats.
    - **The size:** one for every caption of a preview, the largest at which every caption fits its band and every line fits the width (86% of it on the iPhone, 84% on the iPad), measured in the browser once the fonts are in. The iPhone's starts from the screenshots' headline size as a share of the width, and "Grow a companion." brings it down to about 86 px of the iPhone's 886. The iPad's starts from 8% of its wider frame, 96 px, where every caption fits as it is.
    - **The motion:**
      - A caption pops in over five frames, a fade and a grow from 92%. The pop counts from the frame before its first, so its first frame already shows it half in, and a caption that takes another's place never leaves a frame with none.
      - A caption fades over four frames only where it leaves on its own, which is "It grew up.". At a cut, or under the caption that follows, it goes at once.
    - **Legibility:** white with the gold highlight, over a soft shadow with a wide halo, since a caption sits over moving water, light rays and the stage-ups' glow. The frog's orange ring passes right behind "32 creatures" and both read.
  - **The encode:**
    - **The settings:** H.264 High at level 4.0, pinned in the encoder's arguments, where x264 would pick its own; yuv420p; BT.709's matrix and primaries with sRGB's transfer (below); a constant 30 fps. x264 runs at `slow` with a one-pass 11.8 Mbps target, held to 12 at most over a 24 Mb buffer. Remotion's `enforceAudioTrack` gives a silent stereo AAC track at 256 kbps and 48 kHz.
    - **The rate is asked for above the range,** because x264 spends less than it is given on footage this calm. Asked for 11 Mbps it gave 10.1 on the iPhone and 9.9 on the iPad, which App Store Connect would refuse. 11.6 gave 10.4 and 10.3.
    - **The transfer is tagged sRGB's.** The takes hold sRGB values, tagged sRGB in BT.709's primaries (part 7), and Chrome composes the frames in sRGB, so the frames hold sRGB values too. Tagged BT.709, a colour-managed player, the App Store's AVFoundation among them, would decode them on BT.709's curve and draw every mid-tone lighter than the app does.
      - `-color_trc` alone doesn't do it: ffmpeg 7.1 encodes a frame with the colour its filters gave it, and Remotion's BT.709 conversion (zscale) sets that.
      - So `appStoreEncode` tells zscale the transfer is sRGB's on both sides. That converts nothing (the same YUV, byte for byte) and tags the frames sRGB, the screenshots' colour.
    - **A render plays each shot from a 4:4:4 clip.** Remotion's compositor decodes 4:2:0 H.264 about 2.5 levels of 255 dark, a patch of the water at 56.2, 56.8 and 84.6 coming out as 53.5, 54.3 and 82.2, as ffmpeg's own fast path does. The browser's decode, an exact BT.709 decode and the screenshots agree on the true values.
      - `toneMapped={false}` changed nothing, and 4:4:4 decodes exactly. So a render's stage cuts each shot's frames out of its take into a clip of its own (`cutClip` in `cli/footage.ts`: the exact frames, the chroma brought up precisely, x264 at CRF 4). The rendered colours land within about 0.3 of a level of the exact decode.
      - Remotion Studio plays the takes as they are, since the browser decodes them exactly, and Chrome can't play 4:4:4 H.264 at all.
    - **Rendered:** both previews are 24.0 s, 720 frames, H.264 High 4.0, with audio at 253 kbps. The iPhone's runs 10.53 Mbps over 32.4 MB and the iPad's 10.45 Mbps over 32.1 MB. They take 50 s and 68 s to render, four frames at a time, in a run of about 2 minutes 20 for the whole en-US render with the screenshots.
  - **The poster frame moved to 0:02.4,** where the script's own reason for it falls: the peak of the completion's glow. "Tank complete!" comes in at 2.1 to 2.2, preview frames 63 on the iPhone and 65 on the iPad, and the bloom's ring peaks about a quarter of a second later, drawn round the grown betta with the header whole above it. At 3.5 the glow has faded to sparkles over the calm tank, which is what Apple's default 0:05 shows.
  - **The marks against what is on screen,** by frame differences around each mark:
    - Every iPad mark lands within about a frame of what it marks, and so do the iPhone's squid, firefly and Day 3 marks.
    - The iPhone's `bubbles-complete` marks come about two frames after the stage-up and "Tank complete!" start.
    - The iPhone's poison frog take is offset as a whole, every visual about six frames before its mark, likely its first frame drawn late after the launch mark. So its clip opens with the flourish already starting, where the iPad's has six frames of the tadpole first. The change still reads, since the old sprite stays visible behind the glow for its first third of a second, so the take stands.
  - **Watched and judged:** each preview at full size, frame by frame across the opening, the Day 3 climb to the cheer, the stage-ups, the Gallery and the end, and at every cut and caption change on both devices.
    - **The opening** reads muted: "You walked." over the nearly grown betta as the bar fills, the flourish at 1.0 under "It grew up.", then "Tank complete!" with the bloom, 5 days and 40,000 steps.
    - **Day 3:** the count climbs, the bar stops at 20,000 and the stage-up plays at 8.5 under "A new stage every few days". The caption changes as "Goal met" comes in, and Bubbles loops at 10.1.
    - **The stage-ups** each read in their 1.2 s, over three different waters, under one caption that holds across the cuts.
    - **The Gallery** opens on 12 of 32. On the iPhone it scrolls through the biomes. On the iPad the whole collection is on screen (part 8), so it barely moves, and it shows the set at a glance. Its few near-still frames are the take's own.
    - **The end:** Bubbles swims calmly under "Walk more. Grow a companion." to the last frame.
    - **Against the script,** every beat lands within a frame or two of its time, and the captions are its words, with the line breaks and highlights the copy now carries.
    - **Known in the takes, left as they are:** the iPhone's carry the Dynamic Island, and the iPad's status bar carries "Pixfin Dev" and the recording's date, with the window's resize arc in the bottom-right corner (part 12). No caption comes near any of them.
  - **Checked:**
    - `npm run typecheck` passes, and `npm run check` lists only the eight copy files part 11 writes; the timeline passes.
    - `npm run render -- --lang en-US` renders both previews and every check passes. The 14 screenshots it renders are byte for byte the ones before this part, and the watch frame copies through.
    - `npm run studio` stages the 14 screenshots and both previews. The browser pane couldn't open the Studio itself, so stills rendered from the Studio's stage stood in for it.
    - No tests added: the studio has no test suite, and no Swift changed.

## Part 10. The previews' audio slot

- **Status:** Not started.
- **Needs:** part 9.
- **Job:** a place for the audio the user delivers later, and what they need to make it to the cut. No audio is generated or fetched.
- **Build:**
  - **The slot:** one delivered stereo file, kept in `marketing/studio/audio/`, laid under both previews, since the timeline is the same on both devices and in every language. Its length is checked against the timeline (`PREVIEW_SECONDS` in `src/timeline.ts`, 24 s); until it exists, the previews carry a silent stereo track. Part 9 left the pieces: the composition is `src/preview/Preview.tsx`, where the audio goes under the shots, and the render's encode (`PREVIEW_ENCODE` in `cli/render.ts`) already makes the stereo AAC track at 256 kbps and 48 kHz, silent while the composition has no audio (`enforceAudioTrack`).
  - **A cue sheet** written beside the previews: the time of every event the sound should hit (each stage-up, the completion, the cheer, every cut), read from the takes' marks (each take's `<take>.json`, part 7), so the audio can be made to the frame. The marks are `stageUp`, `complete`, `cheer` (the loop-the-loop, where `reaction-loop.m4a` goes) and `scroll` (part 8). Today's ring closing in `bubbles-day3` has no mark of its own: it lands a third of a second before the cheer (`GOAL_MET` in `src/timeline.ts`, measured frame by frame in part 9). Take the times from `resolvePreview` (`cli/preview.ts`), which resolves the cut against each device's takes, so the sheet holds the frames the render cuts. The two devices' cuts can differ by a frame, and one shared track has to sit between them.
  - **Where a mark is off what it marks** (part 9's As built): the iPhone's poison frog take shows its flourish about six frames before its mark, and its `bubbles-complete` about two. A sound placed on those marks comes late on the iPhone. Place each sound where the flourish starts on screen, or record the take again first.
- **Done when:** a stand-in track (silence or a tone of the right length) goes in and comes out under both previews, and the cue sheet lists every event.
- **README to fix:** none.

## Part 11. Nine languages

- **Status:** Not started.
- **Needs:** parts 4, 5 and 9.
- **Job:** every screenshot and both previews in all nine locales.
- **Build:**
  - The eight other copy files: headlines with their highlight, and the preview's captions, written straight in, then a separate review pass. Where a caption repeats the app, quote the app's string by key.
  - Line breaks are the copy's (`\n`), and the browser must never add one inside a word (`word-break: keep-all` for Japanese and Chinese; Japanese also has `auto-phrase`). A headline's lines already never wrap: since part 1, a line too wide for the canvas scales the whole headline down instead, so for headlines fit means how far each one had to shrink. Captions have had the same treatment since part 9, with one difference: one size fits all of a preview's captions (`src/preview/Captions.tsx`), so a long line in one caption shrinks every caption in that locale's preview. Every frame checked for fit in every locale, frame 2's cards among them: they were placed against the en-US grid's text (part 3's As built), so look for one cutting into a header or a caption. Frames 3 to 5's pieces were fitted to en-US too (part 4's As built): frame 3's card grows up from the screen's bottom edge, so a taller card (a stage or a date that wraps) reaches further up toward the betta; frame 5's piece grows up from under the streak line, so a line that wraps makes it taller and brings it toward the card above; and frame 4's Goals met grows down over Your plan. Frame 3's dates are the capture's own, in each locale's format. Frames 6 and 7 too (part 5's As built): frame 7's fact card sits just above the species' name and grows up from there, so a fact that wraps to a third line covers more of the photograph (check it leaves the jellyfish's bell), and the entry's title shares the navigation bar with Raise; frame 6's widget and watch draw the app's own words, and its watch was placed 65 px clear of the canvas's right edge.
  - **The preview's captions** (part 9's As built): en-US's carry their own line breaks and highlights, which the other eight follow. Their bands were measured off en-US's takes (`CAPTION_LAYOUTS` in `src/preview/Captions.tsx`): the growing tank's from under the day line, the finished tank's from under "Your betta has fully matured.". A day line or that subtitle that wraps in another language reaches further down, so check every caption clears both, on both devices. `npm run render -- --lang <locales>` renders the previews with the screenshots, and `--frame preview` renders them alone.
  - Captures and takes for all nine. Both are long runs, so ask first:
    - **The captures** are 18 passes of about five minutes each since part 5.
    - **The takes** are six recordings a locale on each of two devices, each eight or ten times its length. Part 8's en-US run took about 8 minutes of recording and conforming on the iPhone and about 11 on the iPad, plus a minute a device to boot and warm up.
    - `npm run record -- --lang <locales>` records them, one device at a time.
    - **The words in the takes follow the locale:** the line under the bar ("today", then "tomorrow", never a weekday) and the day line's stage. Part 8 placed the walks by steps, so no locale changes them.
    - **Check each take's marks against what it shows,** frame by frame around each mark. Part 9 found the iPhone's poison frog take showing everything about six frames before its marks, where the others land within a frame or two; the cut is placed by the marks, so record such a take again.
- **Done when:** all nine locales render with no fall back, and the part has checked every frame and caption for fit.
- **README to fix:** none.

## Part 12. The iPad deck

- **Status:** Not started.
- **Needs:** parts 4 and 5.
- **Job:** the seven screenshots for the 13-inch iPad (2064 × 2752), from the iPad captures, in screenshots-studio's iPad frame. A 3:4 canvas wants its own layout, not the phone's scaled. The frame is in `src/devices/DeviceFrame.tsx`, part 1's first-pass iPad layout is `LAYOUTS.ipad` in `src/screenshot/Screenshot.tsx`, and parts 3 to 5's first-pass `ipad` layouts are in `src/designs.ts`. Frame 5's is a long thin strip, since the iPad's card runs the screen's width. Frame 6's second screen draws the extra-large widget there, and its first pass shrinks it to 0.8 to clear the creature. Frame 7's iPad entry has its facts on screen at its top, so its first pass lifts the fact out of its own spot (the iPhone's comes from the second screen, over the photograph); that row hugs its one line of words, left-aligned, so centred on its spot it overhangs the screen's left edge, where `across: "screen"` (part 5) would centre it.
- **Known in the iPad captures** (part 2): iPadOS 27 draws the app's name in the status bar, the Debug build's "Pixfin Dev", beside the run's real date, which `simctl` can't override (it sets only the time); and a window's resize arc sits in the bottom-right corner. The water captures have neither, since `WaterShowcaseView` hides the status bar and the system overlays. Settle both in the captures rather than by painting over the app. The iPad takes carry both too, for the whole of the iPad preview (part 9's As built): whatever settles them for the captures settles the takes once they are recorded again (`npm run record -- --lang en-US --device iPad`), and the preview follows on its next render.
- **Done when:** the iPad deck holds up beside the iPhone deck and the references, with the reasoning in As built.
- **README to fix:** none.

## Part 13. One lane

- **Status:** Not started.
- **Needs:** parts 10, 11 and 12.
- **Job:** `fastlane screenshots` makes every App Store asset through the studio, and `fastlane metadata` uploads the previews with the screenshots.
- **Build:**
  - **`screenshots`:** build and install the Debug app, capture the stills (snapshot, as today, which since part 2 also leaves each frame's regions and its water), record the takes on both devices, and render with the studio into `marketing/screenshots/` and `marketing/previews/`, which the render's `--out` and `--previews-out` take. `marketing/previews/` isn't in `.gitignore` yet: add it with the switch. The takes are the studio's `npm run record` (part 7), handed the Debug simulator build with `--app`; it finds the simulators, the locales and the takes itself, and installs the build on each simulator before recording. Keep `test:`, `device:` and `lang:`, add `take:`, plus `skip_capture:true` (render from what is on disk) and `skip_preview:true`. The render's `--frame preview` renders the previews alone, but nothing yet says everything but them, which `skip_preview:true` needs.
  - **`store_screenshots`** folds in and goes; `listing` follows.
  - **`metadata`:** stage both previews beside the screenshots and pass `app_previews_path` and `preview_frame_time_code`. deliver's option reads hour:minute:second:centisecond; check what App Store Connect expects before writing the poster's time, 2.4 s since part 9. Read it from the studio (`PREVIEW_POSTER_SECONDS` in `src/timeline.ts`) rather than restating it. deliver skips a preview whose checksum is already up, but a changed one lands beside the old unless `overwrite_preview_videos` deletes every preview first, so purge before uploading, as the screenshots are. `skip_screenshots:true` must skip previews too.
  - **`store_screenshot_sizes`** reads the studio's `devices.json` (`decks.<deck>.screenshot`, and `decks.<deck>.preview` for the previews) instead of parsing compose.mjs. The render goes to `marketing/screenshots/` with the CLI's `--out`. The iPhone deck is now 6.9" (1320 × 2868, part 1), so its screenshots move from App Store Connect's 6.5" set to the 6.9" one; the purge clears the old set first.
- **Done when:** `fastlane screenshots lang:en-US` makes the en-US decks and both previews, and `fastlane metadata lang:en-US` stages them. The upload is the user's call.
- **README to fix:** Part IV §1 and §3, for the lanes as they now run; part 14 finishes Part IV once the old files are gone.

## Part 14. Landing pages, retirement, README

- **Status:** Not started.
- **Needs:** part 13.
- **Build:**
  - **`web_screenshots`** renders from the studio: the phone alone in its frame on transparency, WebP, the nine web locales, as compose.mjs's `--web` does today. The new frame names go into the web repo's `tools/pixfin/content.json` and its pages are rebuilt; the lane refuses to commit while a page references a missing image.
  - **Delete** `marketing/screenshots/src/` (compose.mjs and captions.json; the bezel moved to the studio in part 1), `tools/refresh_studio_screenshots.py`, the old studio's lines in `.gitignore`, and the DEBUG seeds and launch flags nothing uses any more: part 2 kept the old frames' (`screenshotHome`, `screenshotCompleted`, `screenshotFloodedForest`, `screenshotGallery` with `AppLaunch.screenshotRoster()`, `screenshotMeet`, `screenshotGlances`, and the by-hand `screenshotWatch` and `screenshotWidget`) for parts 4 and 5 to take up. Part 4 took up none of them: frame 3 has its own seed (`screenshotGrowUp`) rather than `screenshotCompleted`'s jellyfish, and frame 4 reuses `screenshotProgress`, which `ProgressUITests` uses too, so it stays. Part 5 took up `screenshotGlances`, so it stays too: `GlanceShowcaseView` is 06_Glance's second screen now, and `GlanceShowcaseFixture` the tank frame 6 and the watch deck show. Frame 6 has its own seed (`screenshotGlance`) rather than `screenshotHome`'s clownfish, and frame 7 reuses `screenshotCollect`. The untracked `tools/screenshots-studio/` can't be recovered once deleted, so the user deletes it after copying anything they want.
  - **README Part IV** rewritten for the studio: §1 the screenshots, §2 the takes and the preview (the TikTok take can move to the recorder too, ending its by-hand recording), §3 the upload; the two hand-captured extras retire, and §1's 06_Progress paragraph, which still describes the goldfish the seed had before part 4, goes with the old frames, as does its 07_WidgetAndWatch paragraph; its 08_WatchGlance is Sunny the clownfish now (`GlanceShowcaseFixture`), not "07's guppy". Fix the references elsewhere, such as Features §3.18's light and dark marketing variants (the set is Dark only), and Stack §4.1's module tree and §4.4, which still describe `GlanceShowcase` as the 07_WidgetAndWatch frame over the empty tank's water. Features §3.7.3 says the video takes suppress the goal cheer: since part 8 one of them, `bubbles-day3` (`steps-goal`), walks its own goal on camera and films the cheer. §2's account of the takes gains part 8's: the walk's hold and climb as launch values (`-uitest-video-hold`, `-uitest-video-climb`, whose defaults are still the TikTok take's 8 s and 3 s), `-uitest-video-journey`, the morph shot walking on past its line, and the Gallery scrolling itself.
  - **Memory** brought up to date.
  - Delete this file and README's pointer to it.
