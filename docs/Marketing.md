# Pixfin - Part IV: Marketing pipelines

> Store assets pipeline. Full detail, moved out of README.md so it is not loaded into every conversation. Section numbers are unchanged, so "Part IV §N" references still resolve here.


> How the running app becomes a store listing and a website: the App Store **screenshot** decks and the landing pages' screenshots (§1), the **store metadata** (§2) that ships alongside the decks, and the App Store **product page header** (§3). One lane, `fastlane screenshots`, makes every App Store asset from the real app: it captures the stills with an XCUITest suite and renders them through the studio in `marketing/studio/`. `web_screenshots` renders the landing pages' screenshots from the same captures, and `metadata` uploads the copy with the decks. Section numbering restarts here as in every part.
>
> **There is no App Preview, plan reel, X ad or social take any more.** The studio made the first three until 2026-10-22, when they were removed from it and from the lanes with the take recorder they were filmed by; `VideoUITests`, which drove the hand-recorded TikTok take, and the app's own take hooks (`VideoShot`, `TakeMarks`, the slow-motion time scale) went the same day; git history has the code and the old §2 and §5. Previews already uploaded stay on App Store Connect until they are removed there by hand.
>
> **What lives in the separate `RJLabs.Marketing.Pixfin` repo:** the live links and social accounts (`@pixfin.app` on both TikTok and Instagram), and the creator-outreach method - the sourcing filter, the pitch template and its style rules. That is all of it; references read **Marketing repo §N**.
>
> **Every locale has its copy.** The 2026-11-25 deck's copy is written for all fourteen and reviewed for all but es-MX, which repeats es-ES's; its captures are made by the next `fastlane screenshots` run (the reef deck's were captured and rendered on 2026-10-09). en-GB (British spelling), en-CA (Canadian spelling), en-AU (Australian spelling) and fr-CA (Canadian French), added 2026-10-08, are in the Snapfile, the studio and the metadata; en-GB, en-AU and en-CA show en-US's screenshots and fr-CA fr-FR's, so none of them needs a capture of its own (§2). es-MX, added 2026-12-07, shows es-ES's the same way. The landing pages show each locale's own screenshots too (§1, *The landing pages*).

---

## 1. Screenshots

**The set (2026-11-25).** Search results show screenshots 1 to 3, so those carry most of the weight, and they are built as one picture: an ink-drawn walker strides through frame 1, their arm runs across the seam into frame 2 holding the phone with the real tank in it, and Pixfin, the diving buddy and the app's face, stands at the foot of frame 2 with one arm reaching across the next seam into frame 3's plan. Read left to right in a search result, it is the whole product in one gesture: you walk, your fish grows, you walk a little more each week. The reference is a converting deck the user gave as the brief (kept in `~/Desktop/App Store Screenshots/`, `IMG_1058` to `IMG_1067`): a hand-drawn person, a mascot, one idea a frame, the real app caught mid-action, and a limb crossing from frame 1 into frame 2. The approved mocks it was designed from are in `Pixfin mockup/` beside them (`01_Walk.png` to `07_Health.png`, `01-07_together.png`, `header.png`), with what they were made from in its `source/`. The frame names are what fastlane and the landing pages key on.

**It replaced the reef deck** (2026-10-21 to 2026-11-25): light frames over a painted reef, a gold bezel, a navy headline with a coral highlight, and the creature as the face. Those rules are retired with it; git history has them.

|   # | Frame         | Headline (highlight in bold)                     | Mark      | Picture                                                                                                                        |
| --: | ------------- | ------------------------------------------------ | --------- | ------------------------------------------------------------------------------------------------------------------------------ |
|   1 | `01_Walk`     | Walk **more** / *with* Pixfin                    | circle    | The ink walker mid-stride on warm paper, their arm crossing into frame 2. No fish, no capture of its own.                       |
|   2 | `02_Grow`     | Every walk / **grows** your fish                 | underline | The walker's drawn device holding the real tank (Goldie raised, Pixfin's hello line in a speech bubble); Pixfin large, waving.  |
|   3 | `03_Plan`     | Walk a little more / **every week**              | underline | The real Progress tab in a white phone, Goals met lifted out, enlarged and tilted, today's ring three-quarters full.             |
|   4 | `04_Collect`  | Raise and collect / **32** real creatures        | circle    | The real Gallery in a white phone; the guppy, river stingray and river dolphin tiles lifted as tilted cards (seven on the iPad). |
|   5 | `05_Memories` | Every walk / becomes a **memory**                | underline | No phone: three real memory share cards fanned out (steps, photo, line, date, wordmark).                                       |
|   6 | `06_Glance`   | On your Home Screen. / On your **wrist.**        | underline | No phone: the real medium widget and the real watch glance in its bezel, overlapping, tilted slightly.                         |
|   7 | `07_Health`   | Nothing to log. / Just **walk.**                 | circle    | The Works with Apple Health badge, "Pixfin counts your steps from Apple Health", and Pixfin large, cheering, cut by the foot.   |

**The watch deck** is one frame, `08_WatchGlance` (filed as `watch/01_Glance.png`): the real watch page, uploaded bare at 422 x 514. It is untouched by this design.

**The rules every frame is drawn to.**

- **One idea a frame**, said by a headline and shown by one picture. No small print beyond frame 7's caption, and no ratings, awards or user counts until there are real reviews to quote; nothing seasonal.
- **The ground is flat colour.** Pale water blue `#DCEFF6`; frame 1 alone is warm paper `#FBF8F2`, which is where the walker comes from. Every deck draws the same two colours.
- **The headline** is SF Pro Rounded bold, ink `#10243A`, at most two lines, at most seven words in English (frame 6's two halves only read as a pair whole). The highlighted phrase (the copy's `**...**`) keeps the ink colour and gets a **hand-drawn teal (`#1FA3A8`) ink mark** instead: a loose circle or a double underline, chosen per frame in the design (the table's Mark column), drawn as an SVG stretched over the highlighted run, so it wraps that run's measured box in every language. A circle around a run more than three times as wide as it is tall becomes the underline, so a long translation is never ringed by a flat oval. Frame 1's *with* is a small italic teal word (the copy's single `*...*`).
- **A phone is a plain white rounded body with a soft shadow**, cropped by the frame's foot, its screen the capture. No bezel artwork. The iPad and the folded iPhone Duo draw the same body around their own screen shapes (the Duo's corners tight on the hinge side, round on the other, as the simulator draws them).
- **Every pixel inside a device is a real capture.** Outside a device the studio adds only the ground, the headline and its ink mark, the walker, Pixfin, the speech bubble, the Apple Health badge and caption, pieces cut from captures, and the app's own creature art (the header).
- **A piece lifted out of a capture** is drawn at or under its own pixels (the folded Duo up to 1.12 of them), tilted a few degrees, with the same soft two-layer shadow as the phone, so it reads as that part of the app lifted toward the viewer.
- **Pixfin always wears its default yellow suit**: the app's diver-body, diver-arm and diver-upper-arm sprites, read from the Diver target's asset catalog and painted in the browser through the yellow ramp the app's shell shader uses (`DiverPalette`, `DiverShell.metal`: the same cutoff between gunmetal and shell, the same three stops), with the face's cyan eyes and smile and the warm lamps drawn as `DiverView` draws them. Arms are drawn at the body's own pixel scale, plugged into the sockets, in the app's own poses (`wave`, `raised`, and a reach). **Its flat waist is never visible**: it stands behind something or below the frame's foot.
- **Frames 1 to 3 are one picture.** The studio lays them out as one canvas three frames wide and renders each frame as its slice of it, so the walker's arm and Pixfin's arm line up across the seams to the pixel.
- **The status bar** reads 09:41 with a discharging battery at 100%, as before; captures are Light (the Snapfile's `dark_mode(false)`).

**The art the studio brings** lives in `marketing/studio/art/`, tracked: `walker-iphone.png`, `walker-ipad.png` and `walker-duo.png` (the ink walker holding a device, made by `art/prepare.py` from the drawing in `art/source/`), `apple-health-en.svg` and `apple-health-fr.svg` (the official Works with Apple Health badge, with Apple's licence PDF beside them), and nothing else: Pixfin and the creatures come from the app's catalogs.

- **The walkers.** `walker_iphone_source.png` (2048 x 2048) is a drawing on white with the device's screen keyed in flat `#00FF00`. Every deck draws it: the iPad's own drawing held the device at the end of an arm far too long for the frame (2026-11-26), so the iPad's walker is this one widened too, standing on the right of frame 1 with the front foot crossing the seam as on the phone. `prepare.py` (`uv run --with pillow --with numpy --with scipy art/prepare.py`) turns the green into white, so the studio draws the walker with `mix-blend-mode: multiply` over the ground and the capture under its window, and writes each window's box and corner radius to `art/walkers.json`. The phone's green is 0.448 wide to 1 tall where the iPhone's screen is 0.460 (1320:2868), so the script widens the middle of the device, columns copied from a band clear of the hand and the ink lines, until the window matches; it rounds off the green's two square right-hand corners to the left ones' radius. The folded Duo's and the iPad's walkers are the same drawing widened to 466:678 and 3:4.
- **The badge** is used as Apple supplies it: never altered, translated, tilted or shadowed; French for fr-FR and fr-CA, English everywhere else; below the headline with clear space of a quarter of its height on every side. The licence (`DEVELOPER ARTWORK LICENSE AGREEMENT FOR WORKS WITH APPLE HEALTH.pdf`) is beside it.

**Why each frame looks as it does.**

- **01_Walk** draws no capture of its own: it is the walker, the paper, and the headline. Its picture is the left third of the shared canvas.
- **02_Grow:** Goldie the goldfish, a sub-adult on Day 4 of a first tank at 34,420 of 40,000 steps, with Pixfin's hello up: the creature raised to the top of the water as the app raises it while Pixfin talks, the camera button the only chrome. The suite pins the visit to its hello (`-uitest-screenshot-diver-hello`), so the line up is the projection: "Day 4 with Goldie! Keep it up and Goldie reaches the next stage tomorrow." The studio draws that line in a white speech bubble with an ink outline over the app's own line (`diverLine`), its tail toward the large Pixfin, which stands over the app's small one. **The bubble's words come from the app's Diver String Catalog**, not the store copy: the first sentence of `Day %lld with %@! Stage: %@.` (up to its exclamation mark) and `Keep it up and %@ reaches the next stage %@.` with `Diver.Projection.Tomorrow`, filled with the day and the name, so the bubble says what the app says in every language. Pixfin waves with one arm and reaches across the seam with the other; its waist is below the frame's foot.
- **03_Plan:** the Progress tab over the plan six weeks old (`screenshotProgress`), but today is part-walked: the HealthKit mock's curated history ends today at three quarters of today's goal (`-uitest-screenshot-today-share 0.75`), so the ring the card is lifted for is caught mid-walk rather than closed. The card is lifted from its spot above a dashed teal slot.
- **04_Collect:** the collection of 14 tanks raised back to back (`AppLaunch.screenshotCollection`), Goldie's goldfish raised twice, so its tile carries x2. The header card's "Closest ... to go" nudge is left out while the capture runs (`GalleryHeaderView`, under `screenshotCollect`): small print at store size. The tiles are lifted as the reef deck lifted them (restored 2026-11-26 after one goldfish over a dashed slot read as a regression): the guppy, the river stingray and the river dolphin, a fish, a ray and a mammal, each a card of its square and caption over its own spot, tilted a few degrees; the iPad adds the poison frog, the clownfish, the octopus and the firefly, one from each row the three leave still. The reef deck's offsets, in points, are converted to the new phone's pixels; fitted to the en-US grid.
- **05_Memories:** three memory share cards, each the app's own `ShareCardView(.memory)` drawn alone on a showcase screen (`MemoryShowcaseView`, `-uitest-screenshot-memory N`) from a seeded memory: the seeded photo, its steps, its line (the reader's own, so English in every language) and its date. The studio never draws a photo itself. The photos are `GlanceShowcase`'s resources (`Resources/Memories/`, about 2.6 MB), which every build links though only DEBUG builds draw them. Card 1 is the frame's own capture, cards 2 and 3 are second screens (`05_Memories/card2.png`, `card3.png`); the studio fans them, the park card in front.
- **06_Glance:** the glances showcase is the frame's own capture now (`GlanceShowcaseView`): the medium widget and the watch glance, both showing Sunny the clownfish (`GlanceShowcaseFixture`), the watch cut by its bezel artwork's alpha. The answer to the benchmark rival's loudest complaint, which paywalls both.
- **07_Health:** no capture at all. The badge, the caption (store copy, `screenshots._healthCaption`), and Pixfin with both arms raised. Nothing to log because Apple Health already counts the steps: that is the frame's whole idea.

**The memory photos** (`Sources/GlanceShowcase/Resources/Memories/`) were generated for the deck on 2026-11-25 with fal's nano-banana-2 at 2048 px: an autumn park path at golden hour with a bench, a seaside promenade at sunrise, and a golden retriever on a forest trail seen from the walker; a casual iPhone look, no people, no text. They are invented pictures of an ordinary walk, as a seeded state is, and appear only inside the app's own share card.

**No product page tests yet:** at about 25 installs a week they would take months. Once traffic allows, test screenshot 1's headline first.

### Capturing

- **One lane, two steps.** `fastlane screenshots` makes every App Store asset from the real app. **(1)** It captures the stills: snapshot drives the `ScreenshotUITests` XCUITest suite to produce the **raw device screens** (02, 03, 04, 05, 06) plus the watch frame (08) **on each device in the Snapfile - iPhone 18 Pro Max (6.9") + iPad Pro 13-inch (M5) (13"), both on iOS 27, Apple's two required App Store sizes, and the iPhone Duo, folded (below) - in every Snapfile locale, the nine shipped localizations plus en-GB, en-AU, en-CA and fr-CA**, each seeded to a deterministic state via a `screenshot*` launch flag (`AppLaunch.seedScreenshotStateIfRequested`); snapshot runs the suite once per device per language, writes one folder per language and prefixes each PNG with the device name, and the lane files them into `<language>/{iPhone,iPad,iPhoneDuo,watch}/` and cuts the watch frame down to size. **(2)** It renders them through the studio into the upload set (below). Frames 01 and 07 are the studio's alone: the suite captures nothing for them. The frames that ship are the studio's (`SHIPPED_FRAMES` in `src/designs.ts`, which the Fastfile reads as `studio_frames`, and `node cli/main.ts frames` prints), and that is the list the upload checks a deck against; the suite's own list (`screenshot_test_index`) is only what is captured and pruned from `fastlane/screenshots`.
- **What a frame's test leaves beside its capture**, for the studio to cut and draw from:
  - **Regions** (`recordRegions(of:_:)`): where the elements the studio cuts, covers or places by sit, read by `AccessibilityID` from one snapshot of the accessibility tree, in points with the screen's size, so the studio scales by the PNG's own pixels. Filed as `<frame>.json` beside the frame's PNG. SpriteKit draws the creature and the tree can't see into the scene, so while `screenshotPose` holds it still the scene reports where it draws it (`AccessibilityID.Tank.creature`).
  - **Second screens** (`capturePart(_:of:regions:)`): a frame whose pieces come from another screen captures it in the same test, filed in a folder named after the frame, `<frame>/<part>.png` with its regions. In a folder, because every `NN_*.png` directly in a deck is a frame to the upload, the prune and the studio. 05_Memories files `card2` and `card3`; 06_Glance files `jelly`, the same showcase with Bubbles the moon jellyfish in the widget, which only the product page header draws.
  - snapshot collects only its own PNGs, so the suite writes these to `~/Library/Caches/tools.fastlane/pixfin/` through `SIMULATOR_HOST_HOME`, and `file_capture_extras!` files them once the run is done.
- **The iPhone Duo deck** is the seven frames on the Duo's **folded** outer screen, 1398 x 2034 (466 x 678 pt at 3x), filed as `iPhoneDuo/`. Folded, because nothing else can be captured: erased, the simulator boots folded, XCUITest records the outer screen, and the open screen captures black. Folded, the app takes the regular layout with its tab bar standing down the right side, so the tab bar is no `tabBar` to XCUITest (`openTab` falls back to the tab's place in that column, `uprightTab`), and an upright bar covers no rows (`acrossTheScreen`).
- **A run can be narrowed.** `test:` names frames; `device:` and `lang:` narrow everything. Each takes a comma-separated list and matches loosely - a frame by number, label, full name or test method (`04`, `Collect`, `04_Collect`, `testScreenshot04Collect`), a device by deck folder or full simulator name (`iPhone`), a language by ASC code or its language half (`en` and `zh` are both ambiguous and error). A frame the suite doesn't capture (01, 07) captures nothing and renders. A frame of the shared canvas renders all three of its frames, since each is a slice of the same picture. `fastlane screenshots test:04 lang:en-US device:iPhone` is one xcodebuild pass and a render of that frame. `skip_capture:true` leaves out the capture, rendering from what is on disk.
- **A narrowed re-run is safe for what is already on disk.** `clear_previous_screenshots` globs `<output>/*/*.png`, one level deep, while every filed frame sits two levels down, so a run overwrites what it re-captures and leaves the rest standing. That glob can never remove a frame the suite stopped capturing, so the organizer prunes those itself (`prune_retired_screenshots!`, by the whole suite rather than by the run's selection), as the studio prunes its own decks.
- **Every pass runs on a freshly erased simulator, and only the lane's own simulators go down.** snapshot erases each simulator at the start of every pass (`erase_simulator(true)` in the Snapfile): on iOS 27 the first boot after an erase is the only one that loads XCUITest's accessibility. The lane writes **Full Screen Apps** into an erased iPad (`FullScreenAppsOnErase`) and **dates** the status bar after snapshot's own override (`DatedStatusBar`: 09:41 on Tuesday 9 January 2007). snapshot's own shutdown is of every booted simulator; the lane narrows it to the Snapfile's (`OwnSimulatorsShutDown`).
- **The language axis is App Store Connect's own locale codes**, and that does three jobs: snapshot names the output folder `locale || language`, so the deck is uploadable as it is; iOS falls back within a language, so `-AppleLanguages (de-DE)` resolves the `de` catalog; and numbers, dates and weekday names follow the region. Don't reach for snapshot's `["lang", "locale"]` pair form: it renames the folder to e.g. `ja_JP`, which is no ASC code.
- **The lane deletes snapshot's language cache on the way out** (`clear_snapshot_language_cache!`, in an `ensure`), or a plain Xcode run of `ScreenshotUITests` days later would launch in the last pass's language.
- **Locale-agnostic selectors are a live constraint:** every navigation step goes through `AccessibilityID`, since a selector matching English text stops resolving in the other eight; the Gallery and Progress tabs pass an explicit `fallbackIndex`.
- **fastlane needs a UTF-8 locale:** from a shell without one it stops on "invalid byte sequence in US-ASCII" (`LANG=en_US.UTF-8 LC_ALL=en_US.UTF-8`). Xcode 27 has no Simulator app, so the simulators run headless.
- **Cost:** 13 languages less the four borrowing ones, x 3 devices, five frames plus the watch frame, with three relaunches for the memory cards and one for the jellyfish widget. `number_of_retries(0)`, so the first failure ends the lane, keeping what it collected.

### The studio

The studio (`marketing/studio/`) renders the App Store screenshots, the product page header and the landing pages' screenshots from the captures on disk: **Remotion** (4.0.532, pinned with React and TypeScript, the lockfile tracked), React rendered by its own headless Chrome to PNG stills, with Remotion Studio to preview every asset live with its props. A fresh checkout sets up with `npm ci` (the lanes do it), and the first render downloads the headless shell. The command line is TypeScript Node runs as it is (Node 22.18 or later), with the lanes' selectors:

```bash
npm run studio                    # stage everything on disk and open Remotion Studio (--port, --no-open pass through)
npm run render -- --lang en-US    # the decks and the header, as the lane renders them
npm run render -- --frame header  # one asset alone: a frame or `header`
npm run web -- --lang en-US       # the landing pages' screenshots, into the site's repo
npm run check                     # the copy, the designs, the art, the Diver catalog's bubble line
npm run typecheck
node cli/main.ts frames           # the frames the decks ship, for the lanes
```

```
in   fastlane/screenshots/<locale>/{iPhone,iPad,iPhoneDuo,watch}/NN_Name.png   raw captures, regions and second screens beside them
out  marketing/screenshots/<locale>/{iPhone,iPad,iPhoneDuo,watch}/NN_Name.png  the screenshot decks
     marketing/creative/<locale>/header.png                                    the product page header (§3)
```

- **Where things live.** `cli/` is the command line (`main.ts`; `stage.ts`, `render.ts`, `web.ts`, and the helpers beside them, `diver.ts` reading the bubble's line from the Diver catalog); `src/` the bundle: `designs.ts` (every frame's layout, per deck), `header.ts`, `web.ts`, `screenshot/` (the scene, the white device, the walker, pieces, the bubble, the badge, the headline and its ink marks), `diver/` (Pixfin, posed and painted), `header/`, `web/`, `devices/`. `devices.json` owns every deck's store size and frame, and the lanes read it there (`studio_decks`); `copy/<locale>.json` holds the store copy; `art/` the walkers and the badge.
- **Staging.** Remotion serves its files over HTTP, so every run stages what it draws into a folder of its own (`.stage/<run>/`, ignored): a `public/` of the captures and art, **hard-linked** (Remotion's file server refuses symlinks), and `stage.json`, every asset with its props resolved in Node, which the bundle imports through the webpack alias `@stage`. Remotion Studio and a render therefore draw exactly the same data.
- **A design is data** (`SCENES` in `src/designs.ts`): a scene is one frame or several side by side, each frame with its ground and its headline's ink mark, and per device a list of layers in the deck's own pixels, x measured across the whole scene: a `phone` (a capture in the white body), a `walker` (the art, holding a capture in its window), `piece`s (regions of a capture or a part, union and grow in points, drawn at a scale of their own pixels, centred on a point or lifted from their spot on a phone by an offset, tilted, optionally over a dashed `slot`), `pixfin` (pose, face, body width and place), the speech `bubble` (over a region of a capture), the `badge` and `caption`. Every frame renders the whole scene shifted by its own slice, so seams line up exactly.
- **The layout.** The headline sits at the top of its frame: 0.112 of the iPhone's width, 5.2% of the iPad's height, 0.075 of the Duo's width, centred in 0.9 of the frame (0.86 on the iPad). **Lines never wrap:** a line wider than that scales the whole headline down, measured from a hidden copy at full size, and the ink mark scales with it. The phone is 0.765 of the iPhone's width with its top at 0.28 of the height; the iPad's and the Duo's are designed alike for their own canvases (`designs.ts` says each one's numbers and why).
- **Every output is checked** against its deck's store size, and the run fails on a miss rather than at upload. Every output deck the run touches loses the frames no design produces any more. Watch frames are copied through untouched. Renders of stills are byte for byte reproducible.
- **The fit table.** Every render prints each headline's size as a share of its full size, which is what says whether a language's copy still reads at search size; the pictures say the rest.
- **Why the decks render to a different folder than the raws:** deliver defaults to `fastlane/screenshots`, which snapshot wipes on every run, so finals written there would be destroyed by the next capture. §2's upload stages from `marketing/screenshots/`.

### The copy, in nine languages

- **Store copy lives in `marketing/studio/copy/<locale>.json`, deliberately not in the app's catalogs**, which is what keeps it out of the app bundle. Each file holds the seven headlines (`screenshots`), frame 7's caption (`screenshots._healthCaption`) and the header's line (`header`); file names are ASC codes. A headline is at most two lines (`\n`), exactly one highlight (`**`), at most seven words in English, and may carry one small italic aside (`*...*`, frame 1's *with*). `npm run check` reports every missing file or headline, unknown key, and em or en dash (CJK `——` and German `–` excepted) at once, and nothing ever falls back to English.
- **Pixfin's speech bubble is not store copy**: it is read from the app's Diver catalog (above), so it can never disagree with the line in the phone.
- **Written straight into the files, then reviewed in a separate pass**, one reviewer a language, reading against en-US's, the app's catalogs and the renders, and measuring every line it proposed. What that pass learned: a line wider than the canvas shrinks its whole headline, so lines that shrank were reworded into the phrasing the language reaches for first rather than cut word by word; the highlight must be a phrase the ink mark can wrap whole, so it never straddles a line break; the 32 are species, as the Gallery counts them.
- **No break inside a word:** display lines are `white-space: nowrap` with `word-break: keep-all`, so the copy places every break. **A full-width mark ending a line** leaves its em box blank after its ink, which pulls a centred line left; `MARK_TRIM` in `cli/copy.ts` pulls the mark's end in by that blank (0.5 em in ja, 0.55 in zh-Hans, 0.33 in zh-Hant).

### Checking a locale after a re-render

Look at every frame in each language, the long ones above all: the ink mark must wrap its whole phrase, frame 2's bubble must stay inside its frame and clear of Pixfin's helmet, and frame 4's lifted tile needs its caption where en-US has it.

### The landing pages

`fastlane web_screenshots` renders iPhone captures for the nine localized landing pages at rjlabs.app/apps/pixfin/, which live in the separate `RJLabs.Web.RJLabs` repo, and commits them there. **It never pushes unless asked** (`push:true`): that repo's main branch is the Netlify deploy, so a push republishes the site.

```
in   fastlane/screenshots/<locale>/iPhone/NN_Name.png
out  <web repo>/public/apps/pixfin/img/<page>/nn_name.webp
```

- **The phone alone, on transparency:** each captured frame's iPhone capture (02, 03, 04, and 05's and 06's showcases are not phones, so the pages show the captured screens: 02_Grow, 03_Plan, 04_Collect) in the same white body as the store deck, with no headline (the page writes its own heading beside it, in real, translatable text) and no pieces, its shadow baked in (a CSS shadow would trace the image's rectangle), as 848 x 1646 WebP (`src/web.ts`; cwebp, its alpha lossless; 1595 tall until the white phone replaced the gold bezel, whose proportions cropped the capture). The studio reads which pages there are and the locale each shows from the site's own `tools/pixfin/storefronts.mjs` (`LOCALE_MAP`), and refuses to render at a size other than the one the pages declare (`SHOT_W` / `SHOT_H` in `tools/pixfin/build-pages.mjs`).
- **The pages name their screenshots in the site's `tools/pixfin/content.json`** (each tour card's `id`, `img`, title and body; a card's title is its frame's store headline on one line), and the hero's two phones by frame in `build-pages.mjs` (`02_Grow` in front, `04_Collect` behind). A renamed frame therefore needs the pages rebuilt (`node tools/pixfin/build-pages.mjs`) **and committed before the lane runs**: the lane commits only images, and its render deletes every retired frame from every page's folder, so it stops without committing while a committed page names a missing image. Checking the working tree instead would let a push deploy the deletion under the old pages.
- **The social cards** (`tools/pixfin/build-cards.mjs`, one 1200 x 630 card a page, under `img/social/`) draw the hero's two phones from the screenshots, so the lane rebuilds them every run, after its page check and before its commit, and commits them with the screenshots: a refresh needs nothing run by hand.
- **A page can show another locale's screenshots:** its `screenshotsFrom` in `content.json`, which the page builder follows. No page uses it now: all nine show their own (since 2026-10-10).

---

## 2. App Store metadata (`fastlane/metadata/`)

The store copy is checked in beside the code, one folder per locale, and uploaded by the `metadata` lane. **Folder names are App Store Connect's own locale codes** - `en-US`, `de-DE`, `es-ES`, `fr-FR`, `it`, `pt-BR`, `ja`, `zh-Hans`, `zh-Hant`, some regioned and some not, exactly as Apple names them. They are the same codes the screenshot lane files its decks under (§1), and **that pairing is the point**: a locale's decks live in `marketing/screenshots/<locale>/` (§1) and its copy in `fastlane/metadata/<locale>/`, so neither can ship without the other being obviously absent. Staging reads both, and errors by name - *"No iPhone deck for ja"*, *"No metadata for ja"* - before anything is uploaded.

**A regional listing shows its parent's assets where its store copy matches** (`REGIONAL_ASSET_PARENTS` and `borrowed_asset_locale` in the Fastfile): en-GB, en-AU and en-CA show en-US's, fr-CA fr-FR's, and es-MX es-ES's. The screenshots are borrowed when `copy/<locale>.json`'s headlines equal the parent's, and are then neither captured nor rendered for that locale, but staged from the parent's folder for upload. That is every regional locale today: fr-CA's lines carry none of the marks Quebec spaces differently, so it says what fr-FR says (its captures then show fr-FR's app, whose Pixfin bubble spaces its ! the French way). **What it costs**: the regional spelling inside the phone (*colour*, *cosy*) never reaches those assets. Change a regional headline and that locale captures its own again; refresh borrowed screenshots by running their parent (`lang:en-US`). `borrow:false` on `screenshots`, `metadata` or `listing` turns it off, so every locale makes and uploads its own (`fastlane listing borrow:false` for the full pipeline everywhere).

**Seven files per locale, all fourteen locales complete** (audited 2026-10-07 - every field inside its App Store limit; the marketing URL added 2026-09-01, the promotional text removed 2026-10-07):

| File                   | App Store field  | Limit |                                 Longest locale on disk |
| ---------------------- | ---------------- | ----: | -----------------------------------------------------: |
| `name.txt`             | App name         |    30 |                         30 (`es-ES`, `fr-FR`, `fr-CA`) |
| `subtitle.txt`         | Subtitle         |    30 |                                              30 (`it`) |
| `keywords.txt`         | Keyword field    |   100 |                         98 (`en-US`, `en-GB`, `es-ES`) |
| `description.txt`      | Description      |  4000 |                                         1129 (`fr-FR`) |
| `release_notes.txt`    | What's New       |  4000 |                                          632 (`fr-FR`) |
| `support_url.txt`      | Support URL      |     - |            `https://rjlabs.app/pixfin/v2/support.html` |
| `marketing_url.txt`    | Marketing URL    |     - | `https://rjlabs.app/apps/pixfin/`, a page per language |

**en-GB is the en-US listing in British spelling** (cosy, towards, any time), with a subtitle and keyword field of its own (next paragraph). Its marketing URL is the English page, since the site has no en-GB one. The studio's `copy/en-GB.json` matches en-US word for word, because en-US's headlines carry no American spelling; the British spelling the en-GB screenshots show comes from the app's own en-GB catalog (Stack §3.3).

**The en-US, en-GB, zh-Hant, ja, fr-FR, de-DE and pt-BR keywords were revised on 2026-12-07** from the keyword tracker (the RJLabs.Tools.ASO repo), which follows their ranks daily in the US, GB, TW, JP, FR, DE and BR storefronts. Figures are popularity/difficulty: Apple's own score, and the tracker's, which is not comparable with the ASO Atlas figures below. The big step terms (*step counter* 56/82 in the US) are held by apps with far more ratings, so the fields aim at smaller searches that fit the app:

- **en-US**: *Cute* in the subtitle completes *cute step tracker* (21/38) with the name; *tiny* is for *tiny aquarium* (31/41), *watch* for *watch pet* (28/41), *screen* for *screen pet* (35/48), *phone* for *phone pet* (30/54), *build* for *build a aquarium* (23/30). *count*, *gamified*, *reminder* and *collect* made room.
- **en-GB**: *screen* for *pets on screen* (27/27), *raise* for *raise a pet* (24/41), *phone* for *phone pet* (22/45), plus *cute*, *tiny* and *watch*, whose phrases Apple lists no GB popularity for. *plan*, *reminder* and *collect* made room.
- **zh-Hant**: added 電子寵物 (37/48), 桌面寵物 (29/50), 散步 (37/58) and 記步器 (30/56) in free space. 步數遊戲 (33/38) already ranked 4th in TW, so keep it.
- **ja**: added 万歩計ゲーム (29/41), バーチャルペット (29/48) and ウィジェット, for 歩数計ウィジェット (34/51), in free space. Upload it after the X test in Japan (§4) ends on 2026-12-10, so their effects can be told apart.
- **fr-FR**: a harder market, where three step apps have over 100,000 ratings each. *compagnie* is new, for *animal de compagnie* (23/46), as are *élever*, *compter* for *compter les pas* (24/64), *jour*, *bocal* and *widget*. *suivi*, *activité*, *habitudes*, *quotidien* and *plan* made room. The name and subtitle stay: they carry *jeu aquarium* (78th) and *compteur de pas* (46/77), which is too contested to rank for yet but brought installs from the French ads, and *podomètre* (48/81) is no easier.
- **de-DE**: the subtitle *Virtuelles Haustier, Aquarium* replaces *Deine Schritte, dein Aquarium*, whose *deine* and *dein* nobody searches for. It carries *virtuelles Haustier* (22/45) whole and keeps *Aquarium* (41/49); *spiel* completes *Aquarium Spiel* (23/37). *spazieren* + *gehen* (28/46, 143rd) and *schrittziel* (14th, not listed) stay. *schritte* moves to the keyword field, *widget*, *watch* and *sammeln* are new, and *aktivität* made room. The name stays: *Schrittzähler Tier* ranked 3rd, though Apple lists no popularity for it, and *Schrittzähler* alone (58/82) is out of reach. *challenge* (*Schritte Challenge* 22/45) and *pixel* (*Pixel Pet* 28/47) are left out, since the app has neither.
- **pt-BR**: the name *Jogo de Aquário e Pet* replaces *Aquário, Mascote, Jogo*. It keeps *aquário* (35/42, 174th) and carries *jogo de aquário* (not listed/34, 53rd) whole, and *pet* completes *jogo de pet* (32/46) and *criar pet* (22/44, 37th). *Bichinho* moves up to the subtitle, for *bichinho virtual* (36/51) and *jogo de bichinho* (24/48), and *mascote* down to the keyword field. *cuidar* is new, for *cuidar de pet* (32/51), as are *autocuidado*, *fofo* and *animal*; *meta*, *atividade*, *hábitos* and *diário* made room. *Meu pet* (33/32) is left out: its results are vet records for real pets.

*Tamagotchi* is left out everywhere as Bandai's trademark (App Review guideline 2.3.7). Compare ranks three to four weeks after the change is live.

**en-CA is the en-US listing in Canadian spelling**, which differs from it in one word (*towards*; Canadians write *cozy* and *anytime* as the US does), with a keyword field of its own, researched in the CA storefront with ASO Atlas on 2026-10-08 on the en-GB rule: popularity roughly 25 to 50, difficulty at or under about 55. Tokens complete phrases with the name and subtitle or each other - *tank* for *fish tank* (44/41), *self* + *care* for *self care* (48/39), *self care pet* (47/40) and *pet care* (41/45), *widget* for *widget pet* (39/39), *pocket* for *pocket pet* (31/33), *challenge* for *step challenge* (44/42), *daily* + *steps* for *daily steps* (35/44) - or stand alone (*goldfish* 47/45, *betta* 47/51, *exercise* 36/48, *reminder* 51/55, *aquarium* 47/59, the one kept slightly above the band for its popularity). Name and subtitle already cover *fitness tracker* (48/44), *walking tracker* (35/47), *fitness game* (31/33), *walking game* (31/34), *fish game* (28/42) and *step tracker* (28/47). Left out below the floor: *virtual pet* (8), *walking app* (9), *fish pet*, *aquarium game*, *habit pet*, *gamified*, *cute pet*, *step goal*; and as too contested: *step counter* (48/62), *pedometer* (48/80), *habit tracker* (53/60), *walk* (46/76), *widget* (57/84). Several figures are ASO Atlas estimates rather than Apple Search Ads measurements, and *steps* went in unmeasured (it was still queued), so re-measure once the listing has been live a few weeks; the field has 8 characters spare. Its marketing URL is the English page. The studio's `copy/en-CA.json` matches en-US word for word; the Canadian spelling its screenshots show comes from the app's en-CA catalog.

**en-AU is the en-GB listing word for word** (cosy, towards and any time are Australian spelling too), with a keyword field of its own, researched in the AU storefront with ASO Atlas on 2026-10-08 on the en-GB rule: popularity roughly 25 to 50, difficulty at or under about 55. Tokens complete phrases with the name and subtitle or each other - *tank* for *fish tank* (38/39), *widget* for *widget pet* (36/37), *self* + *care* for *self care* (47/39) and *pet care* (41/47), *goal* for *step goal* (47/40) and *goal tracker* (50/48), *steps* + *counter* for *steps counter* (41/45) and *steps counter for walking* (49/41), *challenge* for *step challenge* (44/37), *daily* for *daily steps* (33/38), *habit* for *habit game* (39/35), *app* + *health* for *step app* (47/41) and *health app* (47/38), *aquarium* for *aquarium games* (47/33), *pocket* for *pocket pet* (30/39) - or stand alone (*exercise* 46/46). Name and subtitle already cover *walking tracker* (51/45), *fitness tracker* (42/43), *step tracker* (28/42), *walking game* (31/33), *fitness game* (31/34) and *fish game* (28/42). Left out below the floor: *virtual pet* (8), *walking app* (9), *walk tracker* (6), *pet game* (6), *fish pet*, *aquarium game*, *habit pet*, *gamified*, *cute pet*, *steps game*, *goldfish*, *betta*, *cosy game*, *walk*; too contested: *pedometer* (49/79), *widget* (56/83), *fish* (50/79), *companion* (50/69), *habit tracker* (52/61), *reminder* (53/59), *motivation* (51/59); off-topic despite fitting the band: *step up* and *walking pad*; and *tamagotchi* (47/38) as Bandai's trademark, as in en-GB. Several figures are ASO Atlas estimates rather than Apple Search Ads measurements, so re-measure once the listing has been live a few weeks; the field has 2 characters spare. Its marketing URL is the English page. The studio's `copy/en-AU.json` matches en-US word for word; the Australian spelling its screenshots show comes from the app's en-AU catalog.

**There is no en-NZ listing, because App Store Connect has no such locale**: the New Zealand storefront shows the en-GB listing, its keywords and screenshots, which is already New Zealand's spelling. The app's en-NZ catalog (Stack §3.3) is for the app alone.

**fr-CA is the fr-FR listing in Quebec typography**, no space before ? ! and ;, with a keyword field of its own, researched in the CA storefront with ASO Atlas on 2026-10-08 on the same middle-band rule. **The Canadian storefront indexes the en-CA and fr-CA listings together**, so the field repeats no token from en-CA's name, subtitle or keywords, nor from its own name (*Jeu Aquarium Compagnon*) and subtitle (*Podomètre et plan de marche*, which already carries *podomètre* 47/35 and *marche* 47/43). *nombre* + *pas* complete *nombre de pas* (47/37), *activité* + *physique* *activité physique* (42/38); the rest stand alone: *santé* (47/43), *marcher* (45/40), *rappel* (47/36), *cosy* (46/41), *kawaii* (38/53), *poisson* (25/36), *bouger* (20/35) and *collection* (30/59, slightly above the difficulty band). Left out below the floor: *compteur de pas* (7), *exercice* (6), *jeu de poisson* (6), *compagnon* (9), *habitudes* (12), and *animal virtuel*, *aquarium virtuel*, *jeu aquarium*, *poisson rouge*, *suivi de pas*, *objectif de pas*, *remise en forme*, *mignon*; too contested: *fitness* (58/72), *motivation* (46/65); and *tamagotchi* (48/40) as Bandai's trademark, as in en-GB. About sixteen terms (*poids*, *promenade*, *routine*, *jeux*, *calories* among them) never finished measuring, so re-measure once the listing has been live a few weeks; the field has 13 characters spare. Its marketing URL is the French page. The studio's `copy/fr-CA.json` is fr-FR's with the same typography.

**es-MX is a listing for Mexico over the same `es` app catalog**, added 2026-12-07 from the keyword tracker's MX figures (popularity/difficulty, as above). The description is es-ES's with Mexican number format (8,000) and *meta* and *gráfica*. The name leads with *acuario* (37/35) and carries *mascota*; the subtitle has *podómetro* (38/62) and *juego de caminar* (not listed/33). In the keyword field *pecera* (26/24) is Mexico's word for a fish tank, *peces* is 31/45, *cuidar* is for *cuidar mascotas* (33/53), *virtual* for *mascota virtual* (39/58), *cuenta* + *pasos* for *cuenta pasos* (21/54), and *criar* keeps *criar mascota*, where the es-ES listing ranked 28th in MX. *Cuida mi mascota* (39/48) is another app's name, so it is not a target. Not yet read by a native speaker. Its marketing URL is the Spanish page.

**Promotional text is not kept here, and deleting its files did not clear it.** deliver leaves alone any field it has no file for, and it skips an empty value rather than blanking the field (`next unless value.to_s.length > 0` in its `upload_metadata.rb`), so no lane run can clear or change it. App Store Connect keeps whatever promotional text a version already holds, including what a new version copies from the one before, and it is edited or cleared there, by hand.

Limits are **characters, not bytes**, which matters for the three CJK locales: `zh-Hans` keywords measure 96 bytes but 36 characters, `zh-Hant` 137 bytes but 59, and `ja` 161 bytes but 59. Count with `len()` on the decoded string, never `wc -c`.

**The ranked fields are localized per market, not translated from English.** Name, subtitle and keyword field are the three surfaces the App Store actually indexes, and each locale carries its own - `Pixfin: Fish Pet Step Tracker` in `en-US`, `Pixfin: Tier & Schrittzähler` in `de-DE`, `Pixfin: 放置ペット育成ゲーム ヘルスケア` in `ja`, and so on, with a subtitle and a 100-character keyword field written for that market rather than machine-translated. The CJK locales run visibly shorter (a 14-character `zh-Hans` name against 29 in English) because the same meaning fits in fewer characters, not because they are unfinished. The App Store indexes name + subtitle + keyword field as **one pool** and recombines tokens into phrases, so a token repeated across the three is wasted pool - dedupe within a locale before adding anything.

**The description is not indexed** (unlike Google Play), so it is conversion copy only and needs no keyword research to localize - which is why all nine descriptions exist while keyword work is the part that needs a per-market difficulty sweep.

**The web links are per version, so they name the pages that version's build reads.** The Support URL is a field of each version's listing, and every description ends on the Terms of Use and Privacy Policy links Apple asks a subscription app to carry. From 3.0.0 all three point at `/pixfin/v2/`, the pages written for the build that removed water logging (Features §3.17); a listing uploaded before keeps the unversioned support page and the frozen English legal pages, which still describe water logging, as they should for that build. Moving them is an edit to `support_url.txt` and the last two lines of `description.txt` in every locale, made in the same change that bumps `LegalDocument.baseURL`. **One link is not in these files**: the Privacy Policy URL in App Store Connect's App Information is set for the app rather than per version, so it is moved by hand when the version reading the new pages is released.

**No non-localized `deliver` files are checked in** - there is no `copyright.txt`, `primary_category.txt`, `secondary_category.txt`, `privacy_url.txt` or `review_information/`. `upload_to_app_store` only writes fields it is handed, so those stay whatever App Store Connect holds; adding one of those files would start overwriting a field the lane currently leaves alone.

**The `metadata` lane uploads the copy and the decks together**, against the `MARKETING_VERSION` in `Shared.xcconfig` - the same xcconfig every target builds against, so the lane can never target a version the binary isn't (`beta` owns `CURRENT_PROJECT_VERSION` in that file; this lane only reads `MARKETING_VERSION`, so the two never contend).

```bash
fastlane metadata                       # every locale: text and all four decks
fastlane metadata lang:en-US            # one locale - do this first
fastlane metadata lang:en-US stage_only:true  # stage it, say what deliver would upload, stop
fastlane metadata skip_screenshots:true # copy only, the fast path: no screenshots
fastlane metadata screenshots_only:true # the screenshots alone: no copy
fastlane metadata fields:release_notes,description  # only those two fields
fastlane metadata force:false           # confirm deliver's HTML preview before uploading
fastlane metadata creative_only:true    # the header alone (§3): no version needed
fastlane metadata creative:false        # everything but the header
```

**The header (§3) rides with a full run, after deliver.** Staging checks it against Apple's specs before deliver touches anything; once deliver is done it goes up, and a failure there is reported after deliver's success rather than in its place, so nothing deliver sent is undone or hidden. `creative:false` leaves it out; it is placed on the editable version unless `place:false`, and `submit:true` is never implied. `creative_only:true` uploads it alone: no copy or screenshots, no set purged, `upload_to_app_store` never called, and no MARKETING_VERSION read, since a creative asset belongs to no version. It refuses `skip_screenshots`, `screenshots_only`, `fields`, `sync` and `force`. `skip_screenshots:true` and `screenshots_only:true` leave the header alone. A file not on disk is skipped with a note.

Five things about it are load-bearing. **It stages before it purges**, so a missing deck, a wrong-sized frame, or a deck whose frames don't match the frames the studio ships (`node cli/main.ts frames`) - a retired frame still on disk, or one missing - fails before App Store Connect is emptied for an upload that can't run or would put the wrong set back. **It sets `skip_binary_upload`** - binaries are `beta`'s job, and without it deliver hunts for an `.ipa` and fails. **It uses deliver's sync path** (`sync_screenshots`, gated behind `FASTLANE_ENABLE_BETA_DELIVER_SYNC_SCREENSHOTS`, which the lane sets itself so the option can't silently do nothing) rather than delete-then-upload: the default path re-uploads the entire set whenever its MD5 verification is unhappy, which App Store Connect provokes by not always populating `source_file_checksum` promptly - that put 2 watch frames up as 4 and each 7-frame device deck up as 14, silently truncated to ASC's per-set limit of 10. The sync path diffs on `<locale>/<filename>/<checksum>` instead, so a re-run is a no-op. **And it is held to the locales the run targets** (`with_screenshot_sync_scoped_to`, a prepended override of `SyncScreenshots#fetch_localizations` around the deliver call), because deliver's own sync reads every localization of the version: its deletions are `remote - local` across all of them, so a `lang:ja` run would count every other locale's screenshots as missing locally and delete them, and its completion check, comparing every locale's processed count against the screenshots it was handed, could never pass. **That sync path must never run with `skip_screenshots`, and the lane forces it off when it does** - `skip_screenshots` makes deliver's `collect_screenshots` return `[]`, but its runner picks the sync branch on `sync_screenshots` alone, and only the legacy branch that choice bypasses carries the `return if options[:skip_screenshots]` guard; `SyncScreenshots#sync` has none, so it diffs an empty local set against the remote one and deletes every frame. Measured on 2.0.1: a `skip_screenshots:true` run removed all 144 uploaded frames across the nine locales and uploaded nothing in their place. Recovery is a plain `fastlane metadata`, since the composed decks on disk are the source of truth - but the guard is what stops the combination being reachable at all. And **nothing here submits**: `submit_for_review: false`, review submission stays a deliberate act in App Store Connect.

**`screenshots_only:true` uploads the screenshots and nothing else.** It stages the decks alone, empties only the screenshot sets of the locales it targets, and hands the decks to deliver's screenshot sync held to those locales (`with_screenshot_sync_scoped_to`, below), never calling `upload_to_app_store`, so the copy can't change. It takes `lang:`, `borrow:` and `stage_only:`, and refuses `skip_screenshots`, `fields`, `sync` and `force`; the header stays out of it.

**`stage_only:true` is the dry run, and changes nothing on App Store Connect.** It stages everything as above, reads the staged tree with deliver's own loaders - each screenshot's display type from its pixel size - says what deliver would upload and the paths it would be handed, and leaves the tree in a temporary folder it names, for a look before the real thing. For the header it reads App Store Connect but writes nothing: Apple's specs (to validate each file), the library (what is there already) and, unless `place:false`, the versions, then says what would be uploaded, submitted and placed.

`fastlane listing` chains the whole store listing end to end - `screenshots` (capture, render) → `web_screenshots` (the landing pages, §1; a warning rather than an error on a machine with no web checkout) → `metadata`. Only `lang:` is forwarded, deliberately: `device:` and `test:` narrow the capture and the render but cannot narrow the upload, and `metadata` needs all four decks present for every locale it touches, so a narrowed run would either fail while staging or upload a fresh iPhone deck beside a stale iPad one. `push:` goes to `web_screenshots` alone, and stays off unless asked for. `creative:`, `creative_only:`, `submit:` and `place:` go where they apply (§3): `creative_only:true` runs `screenshots creative_only:true` then `metadata creative_only:true`, skipping the landing pages. `stage_only:true` makes nothing (no capture, render or landing-page commit) and runs only `metadata stage_only:true` on what is on disk.

**Re-run the audit after editing copy.** The limits above are the ones App Store Connect rejects on, and a `deliver` failure surfaces them one locale at a time:

```bash
python3 -c "
import glob, os
LIM = {'name':30,'subtitle':30,'keywords':100,'description':4000,'release_notes':4000}
bad = 0
for p in sorted(glob.glob('fastlane/metadata/*/*.txt')):
    lim = LIM.get(os.path.basename(p)[:-4])
    if not lim: continue
    n = len(open(p, encoding='utf-8').read().strip())
    if n > lim: print(f'OVER {p}: {n}/{lim}'); bad += 1
print(f'{bad} field(s) over limit')
"
```

---

## 3. Creative assets: the product page header

App Store Connect's **creative assets** (iOS and iPadOS 27 and later, added 2026-10-05) are optional and sit beside the screenshots. They belong to no app version: they live in the app's Asset Library, are reviewed on their own and are placed into a slot per localization once approved. Pixfin makes one, the **Product page header**: a still at the top of the product page, seen once someone taps into the listing. Apple's spec: 21:9 at 3840 x 1646, JPEG or PNG, no alpha. The review rules ban prices and offers (free trials included), links, (c), unverifiable claims, other stores and anything above 4+.

**There is no search results asset any more (2026-11-25).** Search results show screenshots 1 to 3, which are now one picture built to be read there (§1), and a separate asset in their place would hide it. The studio's search layout, its plate and its lane options went with it. What App Store Connect still holds is removed there by hand: the Search Results slot on each localization of the editable version, and the "Pixfin search results ..." assets in the Asset Library.

**The design (2026-11-25).** Pale water blue `#DCEFF6`, one centred line in ink, *"A step counter with a pet fish."* (the copy's `header`, SF Pro Rounded bold, no highlight and no mark), and under it a row: on the left the mature clownfish above the real Goals met card; in the middle Pixfin cheering with both arms up, its waist hidden behind the real medium widget showing Bubbles the moon jellyfish; on the right the mature blue tang above a real Gallery row (the goldfish x2, the betta, the guppy). Real captures with the screenshots' soft shadows and light tilts; the creatures are the app's own sprites at or under their own pixels. The reference is `Pixfin mockup/header.png`.

**Its pieces are captures, so it is made from the iPhone captures on disk**: Goals met from `03_Plan`, the Gallery row from `04_Collect` (the union of the three cells), and the widget from `06_Glance/jelly.png`, the glances showcase with the jellyfish fixture (`GlanceShowcaseFixture.Subject.bubbles`; at that tank's steps the widget draws the sub-adult medusa). A locale with any of the three missing has no header and the render says so.

**Everything important stays inside what both an iPhone and an iPad show**, measured from App Store Connect's previews on 2026-10-10: an iPhone shows the full height but only the middle ~2500 px, with back and share controls over the top corners down to y 684; a landscape iPad shows the full width but only y 159-1309, with controls down to ~380. The content stays in a 2000 x 760 box at (920, 443) (`HEADER_SAFE_AREA` in `src/header.ts`). `npm run render -- --lang en-US --frame header` writes `marketing/creative/<locale>/header.png`, flattened to opaque RGB at 3840 x 1646. A regional locale borrows its parent's header when their `header` lines match, independently of screenshot borrowing.

### Making and uploading it

`fastlane screenshots` makes the header with the stills whenever the run renders any frame it draws from (03, 04, 06) or the whole set; `creative:false` leaves it out. `creative_only:true` renders it alone from the captures on disk, without a capture pass. It honours `lang:` and `borrow:`. `npm run render -- --frame header` in `marketing/studio` writes it for every locale, including regional locales that the upload may borrow. `fastlane listing` takes `creative:` and `creative_only:` the same way (§2).

It is uploaded by the `metadata` lane (§2), to the app's **Asset Library** through the App Store Connect API (fastlane has no support for it), in the Fastfile's "Creative assets" helpers, apart from the deliver path:

- **Apple's specs are read every run** (`AppAssetLibraryRefData`), never kept: the placement type's spec mappings name the specs and the placement groups. The file is checked against them (size, format, alpha) and fails by name before anything is sent. ASC's own match (`specId`) is checked again after processing.
- **One asset per distinct file.** The API takes no checksum, so each asset's reference name carries one (`Pixfin header 3f2a...`): a re-run finds it in the library and uploads nothing, and locales that show the same file share it. A reservation never committed, or a file whose processing failed, is deleted and uploaded again.
- **A default run uploads and places.** The asset goes into its slot (`PRODUCT_PAGE_HEADER_ASSET`, in the groups its spec fits on iOS) in each locale's localization of the editable version, whatever its review state, replacing the slot's old asset where the group is full: an asset on a version is reviewed with that version, which is what the version page's Header slot shows. The live version takes APPROVED assets only. `place:false` leaves it off the versions; `submit:true`, which needs `place:false` since an asset on a version can't be submitted on its own, adds the not-yet-reviewed assets to a review submission and submits it, refusing an open submission that holds anything but creative assets.
- **A run that places deletes what it replaced.** Placing a new asset only removes the old one's placement and leaves it in the library, so after placing the lane deletes its own older headers (`creative_prune_unplaced!`). An asset goes only when all four hold: its reference name is one the lane gives, it isn't this run's, it is in Prepare for Submission, and it has no placement on either version. `place:false` deletes nothing; `stage_only:true` lists what would go. The old search assets are not the lane's kind any more, so it leaves them for the hand removal above.
- **A run ends on a table**: each locale's asset, its state (`PREPARE_FOR_SUBMISSION`, `WAITING_FOR_REVIEW`, `IN_REVIEW`, `APPROVED`, `REJECTED`...) and the slots it is placed in.

## 4. Apple Ads (`marketing/ads/apple/`)

Apple Ads search results are the one paid channel (decided 2026-12-02, after a French test of
11 Nov - 2 Dec: 715 impressions, 15 taps, 4 installs, EUR 8.64, CPA about EUR 2.16; the brand
keyword *pixfin* converted best, *compteur de pas* broad brought most volume, Search Match
spent EUR 1.68 for nothing). The French test is paused and kept for its history.

- **Access.** The Apple Ads Platform API (v1, `api.ads.apple.com/v1`; ported 2026-12-07 from the
  Campaign Management API v5, which Apple shuts down on 2027-01-26) with an OAuth client made
  under Apple Ads -> Account Settings -> API. The EC key pair lives in `~/.config/apple-ads/` (never the repo);
  `fastlane/.env` holds `ASA_CLIENT_ID`, `ASA_TEAM_ID`, `ASA_KEY_ID`, `ASA_ORG_ID` and
  `ASA_PRIVATE_KEY` (the private key's path). The account (org 25477190, RJ Labs) bills in EUR,
  so every amount is EUR; the role is API Campaign Manager. Requests name the ad account in
  `X-AP-Context: adAccountId=...`; ours has the org's id, so `ASA_ORG_ID` serves for both.
- **US campaigns** (created 2026-12-02), US App Store search results, iPhone + iPad, every ad
  group with a CPA goal of EUR 4.00 (about $4.50), EUR 10 a day in all. They launched on a
  EUR 0.90 (about $1) goal with EUR 0.35-0.50 bids and EUR 5 a day, and got no impressions in
  their first day: a $1 install allows about EUR 0.30-0.45 a tap at the French install rate,
  which loses US auctions. On 2026-12-03 the bids, goal and caps went up to the table's:

  | Campaign          | Ad group         | Keywords                                                 |  Bid | Daily cap |
  | ----------------- | ---------------- | -------------------------------------------------------- | ---: | --------: |
  | `US - Brand`      | Brand Exact      | pixfin, pixfin app, pixfin aquarium, pixfin fish (exact) | 1.00 |      2.00 |
  | `US - Competitor` | Competitor Exact | six step / cozy-pet app names (exact)                    | 1.00 |      2.00 |
  | `US - Niche`      | Niche Exact      | 16 step, walking, pet and aquarium terms (exact)         | 1.20 |      6.00 |
  | `US - Niche`      | Discovery        | Search Match + 4 broad terms; the 16 exact as negatives  | 0.90 |    shared |

  The Niche exact terms: step counter, pedometer, step tracker, walk tracker, walking tracker,
  walking app, walking game, steps game, step counter game, pedometer game, step counter pet,
  fish pet, virtual pet, aquarium game, fish game, virtual aquarium; Discovery's broad terms are
  step counter, walking game, virtual pet and aquarium game. Niche carries the brand and
  competitor terms as campaign negatives, so each search lands in
  one campaign.
- **Weekly optimizer** (`optimize.py`, dry run unless `--apply`): reads the last 14 days of every
  enabled `US - ` campaign and, per keyword, pauses one with no installs past 3x the goal, cuts
  the bid 15% past 1.5x the goal, raises it 10% at or under the goal (cap EUR 2.00) and 10% when
  barely shown (cap EUR 1.60), never below EUR 0.40; Discovery search terms that installed become exact keywords (and
  Discovery negatives), ones that spent 2x the goal for nothing become negatives. It never
  changes a budget, a campaign's status or creates a campaign: those stay a person's call.
  In v1 the CPA goal is the ad group's `cpaCap` (deprecated, but still returned; without one the
  script uses EUR 4.00) and its default bid is `bidStrategy.bid`. Changes go through
  `/keywords/bulk-update`, `/keywords/bulk-create` and `/negative-keywords/bulk-create`, where a
  200 can still hold failed items, so the script prints each failure and counts only the changes
  that went through. The v1 dry runs matched v5 line for line on 2026-12-07 (US, and the paused
  French test); the three write calls have not run live yet, so read the first `--apply`'s output.
- **Only installs are measured.** The app has no attribution (no AdServices token, no tracking),
  so whether an ad install subscribed after the free tanks is unknown; judge spend against the
  App Store Connect subscription reports for the same weeks.
- **X Ads, Japan test** (set up 2026-12-05, apart from the Apple Ads rule above): campaign
  `Japan - Dec 8-10`, one ad group running Tue 8 - Thu 10 Dec 2026 in Japan time
  (2026-12-07 15:00 UTC to 2026-12-10 15:00 UTC), EUR 20 a day, EUR 60 cap, link clicks paid per
  click with automatic bids, timeline + search. Targeting matches the first Japan campaign
  (`Japan test - Oct`, 16-23 Oct): Japan, Japanese, iOS 18.2 or later, ages 25-54, interest
  Health, mind and body (the first campaign's Birdwatching dropped), expanded audience. (The Oct 28 tests had dropped the
  keywords and Birdwatching and used over-21; compare every earlier setup before copying one.)
  The broad keywords are the Japanese App Store's instead of the first campaign's: its keyword
  field (歩数ゲーム, 歩いて育てる, 散歩ゲーム, 歩くゲーム, ウォーキング, 金魚育成) plus the words
  of its name and subtitle (放置, ペット, 育成ゲーム, 歩数計, アクアリウム, 癒し). The ad is the square 32 s video `marketing/ads/x/ja/2026-12-05/1.mp4`
  (uploaded as a 1080 x 1080 copy under 10 MB) in a video website card, with the text of the
  first screenshot's headline, 「もっと歩こう / Pixfin といっしょに」 (Walk more with Pixfin).
  It links to the Japanese App Store page through a campaign link (`pt=128962593`,
  `ct=ad_x_ja_dec08`), so App Store Connect counts its installs. A link-click ad group takes
  only posts with a website card, not a bare video post. The October posts' copy offered a
  7-day free trial, which no longer exists, so don't reuse it.


## 5. Drama shorts (`marketing/studio/src/drama/`)

Organic TikTok / Reels shorts in the "2D animation drama" format (added 2026-12-05): a 9:16,
30-60 s cartoon in which characters talk to each other in their own voices, with no narrator,
speaker-tagged caption cards, fast cuts and a moving camera, ending on the app.

| Episode                                         | Composition     | Length | Creature on the phone                          |
| ----------------------------------------------- | --------------- | -----: | ---------------------------------------------- |
| "My girlfriend disappears every night"          | `Girlfriend`    |   44 s | Goldfish, juvenile to sub-adult at 30,000      |
| "My dad has walked the dog five times today"    | `Dog`           |   43 s | Betta, sub-adult to mature: the tank completes |
| "My girlfriend keeps leaving movie night" (1/2) | `MovieNight1`   |   32 s | None: only Pixfin's voice from her phone       |
| "Part 2: Who is Noodle?" (2/2)                  | `MovieNight2`   |   43 s | Electric eel, juvenile to sub-adult at 30,000  |
| "Pixfin roasts your steps"                      | `PixfinRoast`   |   38 s | None: Pixfin alone, no phone                   |
| "What if you sank to the Mariana Trench?"       | `MarianaTrench` |   66 s | None: you and Pixfin, no phone                 |

- **Girlfriend:** Jake thinks his girlfriend Mia is sneaking out to see someone else, follows her at
  dusk and finds Gerald, the goldfish Mia grows by walking, with Pixfin peeking over the steps panel.
  Gerald changes form at the 30,000 stage line of a first tank's 40,000. It ends with Jake asking for
  one of his own.
- **Dog:** Zoe catches her dad Dave taking Biscuit (a worn-out corgi-ish dog who never talks) out for
  the sixth time. Dave admits his betta, Sir Finsalot, is almost grown up; Pixfin says 120 steps are
  left (39,880 of 40,000). Dave carries the sleepy dog up and down the hall, the tank completes with
  a double bloom, two buzzes and the app's `tank-complete` soundscape, Dave cries, and Zoe asks what
  the app is called. Pixfin answers on the end card.
- **Movie night** is the first two-parter, posted as a cliffhanger. Part 1: Zoe (from Dog) keeps
  pausing the film to walk laps of the block while her boyfriend Theo counts them from the window,
  until a man's voice from her phone says "Keep it up and Noodle reaches..." (Pixfin reading its
  line aloud, the app's voice feature), cut off by a "WHO IS NOODLE?" card and "Follow for part 2".
  Part 2: Theo runs out in his slippers with the popcorn, Noodle is Zoe's electric eel, Pixfin says
  the whole tease line, the eel changes form at 30,000 of 40,000 on their lap together, and Theo is
  hooked. Pixfin's phone voice in part 1 is the same take band-passed (350-3600 Hz) and cut off.
- **Roast** (2026-12-05) is the first with no story and no creature, after the first three read as
  ads: Pixfin does stand-up at a comedy-club mic, roasting step counts bracket by bracket (0, under
  1,000, 3,000, 7,000, 10,000, 30,000), each number slammed in with a boom and a crowd reaction,
  then the room turns red and Pixfin whispers "Comment yours. I read every... single... one." The
  point is the comments: later episodes reply to real ones. Pixfin is ironic and mean on social
  only (roasts, a bleeped swear, menace), never in the app, and never jokes about bodies or weight.
  Its roast expressions (deadpan, smug, shocked, menace with red eyes) are drawn by the episode
  through the `Pixfin` component's `drawFace`, not added to the app's faces. Lines 1-7 are sped to
  1.1x for pace; the swear is bleeped in the voice file (a 1 kHz tone over the word).
- **Trench** (2026-12-06) is the first curiosity explainer, after a reference reel in that genre
  (one question, a chain of facts, a cartoon with a face, word-by-word captions) earned four shares
  per like. Pixfin narrates as you sink together from the surface to Challenger Deep in one
  continuous dive ("Let's say you can hold your breath forever"): the water darkens to black by a
  kilometre, a depth counter runs, an "air in lungs" gauge shrinks by Boyle's law (one atmosphere
  every 10 m), and the landmarks rise past: the deepest scuba dive (332 m), the last sunlight
  (1,000 m), the Titanic (3,800 m) and the deepest fish ever filmed (8,336 m). At the bottom
  (10,935 m) Everest drops into a cross-section with 2 km of water to spare, the pressure is 1,000
  times the surface, you aren't crushed flat (you're mostly water) but a full breath is down to
  about a teaspoon, and a plastic bag got there first (the deepest plastic on record, 10,898 m).
  Every number is a sourced record (Guinness, NOAA, the 2018 Marine Policy debris study); the one
  joke is Pixfin's helmet glass cracking at 332 m ("My suit's rated for sixty. I'm fine."). The
  voice runs at 1.15x, and a film grain sits over everything to read as print.
- **Built entirely in code** with the studio's Remotion. `kit.tsx` is what every episode shares: the
  camera (`World`), shake, captions, headlines, the end card and the soundtrack mixer, driven by an
  `Episode` (speakers, lines, shots, cues, beds, headlines, caption placement and a shot component).
  Each episode is one file in `episodes/`. People are outlined SVG puppets (`Person.tsx`: hair
  styles, cardigan, moustache, glasses, tears, sweat, a lead, something carried), `Dog.tsx` draws
  Biscuit, and `Sets.tsx` holds the living room, high street, park, hallway, the night lounge (with
  its TV light) and the night terrace whose lit window shows whoever is inside. The creatures are the
  app's own stage sprites, Pixfin is the studio's `Pixfin` drawn from the app's diver sprites with
  the app's arm angles (rest 130, raised 28, wave 20 plus a swing), and the end card shows the real
  `02_Grow` capture and the site's app icon. The phone's tank screen (`TankPhone.tsx`) is a cartoon
  of the app, not a capture.
- **Safe zones:** TikTok and Reels cover the bottom fifth and the right-hand buttons, so captions
  sit at y 1180 (or 330 over a phone), at most 800 px wide, and the end card's icon and name end
  above y 1410 with Pixfin left of the phone.
- **Voices and sound** were made once on fal.ai and are kept in `marketing/studio/drama/<episode>/`.
  The lines use ElevenLabs Eleven v4 TTS (Jake = `Liam`, Mia = `Sarah`, Dave = `Brian`, Zoe =
  `Laura`, Theo = `Will`, Pixfin = `Charlie`; stability 0.35, 0.3 for Dave crying; delivery directed
  by audio tags such as `[whispering]`), with per-character timestamps saved as `voices/timings.json` word
  timings, which drive the captions. Ambience and effects come from ElevenLabs SFX v3. The stage-up
  chime and the `freshwater-drift` and `tank-complete` soundscapes are the app's own. Staging
  normalises every file to a per-sound loudness (the table in `cli/drama.ts`). The mouths follow
  each line's loudness frame by frame, and Pixfin's face switches to `cheering` while it talks. The
  final mix is brought to about -14 LUFS.
- **Commands** (from `marketing/studio`): `node cli/drama.ts <episode> render` writes
  `marketing/social/pixfin-drama-<episode>.mp4` (ignored), `node cli/drama.ts <episode> stills 3.5,24`
  renders single frames into `.stage/drama/stills/<episode>` to check shots, and
  `node cli/drama.ts <episode> studio` opens Remotion Studio. A new episode is a file in `episodes/`,
  an entry in `Root.tsx`'s list, its assets in `drama/<episode>/` and its loudness table in the CLI.
- **Rules they keep:** no pricing claims, honest step numbers, and a creature that never talks
  (Pixfin speaks for the app). Nothing in them is about punishment, and nothing shows numbers as
  pressure.
- **Post titles and hashtags** (at most five hashtags a post): Girlfriend: "My girlfriend kept
  sneaking out every night…" with #pixfin #girlfriend #storytime #animation #walking. Dog: "My dad
  has walked the dog five times today 💀" with #pixfin #dadsoftiktok #dogsoftiktok #storytime
  #animation. Movie night 1: "My girlfriend keeps leaving movie night… who is Noodle? (part 1)" with
  #pixfin #girlfriend #movienight #storytime #part1. Movie night 2: "Who is Noodle? (part 2) 🐍⚡"
  with #pixfin #boyfriend #storytime #electriceel #part2. Post part 2 a day after part 1 and pin a
  comment on part 1 linking it. Roast: "Pixfin roasts your steps (comment yours 💀)" with #pixfin
  #roast #steps #comedy #animation; reply to the funniest step-count comments as the next episodes.
  Trench: "What if you sank to the bottom of the Mariana Trench? 🌊" with #pixfin #ocean #deepsea
  #marianatrench #science.
