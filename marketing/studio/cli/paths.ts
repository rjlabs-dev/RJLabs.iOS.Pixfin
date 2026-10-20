import path from "node:path";
import { fileURLToPath } from "node:url";

/** marketing/studio */
export const STUDIO = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");
/** The repository root. */
export const REPO = path.resolve(STUDIO, "..", "..");

/** Where `fastlane screenshots` files its captures: <locale>/<deck>/NN_Name.png. */
export const CAPTURES = path.join(REPO, "fastlane", "screenshots");
/**
 * Where it files the water behind each screenshot, <deck>/NN_Name.png: beside the captures
 * root, as the lane lays them out, wherever that root is.
 */
export const waterRoot = (captures: string) => path.join(path.dirname(captures), "water");
/**
 * The backdrop behind every screenshot of a deck, <deck>.png at exactly the deck's store size:
 * a sunlit reef painted for the set, in place of the app's own water. Tracked, since it is made
 * by hand (generated, upscaled, then resized to the deck's size) and nothing regenerates it. A
 * deck the studio has no frame for yet may have one waiting (iPhoneDuo.png).
 */
export const BACKGROUNDS = path.join(STUDIO, "backgrounds");
/** The Snapfile, which owns the locales and the simulators. */
export const SNAPFILE = path.join(REPO, "fastlane", "Snapfile");
/**
 * Where `npm run record` files the takes: <locale>/<deck>/<take>.mp4, with the marks the preview
 * is cut on beside each, <take>.json. Regenerable and ignored.
 */
export const TAKES_ROOT = path.join(REPO, "fastlane", "takes");
/** Where the takes the same in every locale are filed instead (`Take.shared`): shared/<deck>/<take>.mp4. */
export const SHARED_TAKES = "shared";
/** The folder `take` is filed in for `locale` on `deck`, under the takes root `root`. */
export const takeFolder = (root: string, locale: string, deck: string, take: { readonly shared?: boolean }) =>
  path.join(root, take.shared ? SHARED_TAKES : locale, deck);
/** The app's launch vocabulary: every launch key, the video shots and each language's arguments. */
export const LAUNCH_VOCABULARY = path.join(REPO, "Sources", "SharedUI", "UITestLaunchArgument.swift");
/** The marks the app writes while a take is recorded, and where it writes them. */
export const TAKE_MARKS_SOURCE = path.join(REPO, "Sources", "SharedUI", "TakeMarks.swift");
/** The app's sounds, <name>.m4a: the effects it plays on a moment and the loops it plays under them. */
export const APP_AUDIO = path.join(REPO, "Sources", "AudioServices", "Resources", "Audio");
/** The app's creature art: <species>/<species>-<stage>.imageset. */
export const CREATURE_ART = path.join(REPO, "Packages", "CreatureArt", "Sources", "CreatureArt", "Resources", "Assets.xcassets");
/** A Swift package target's asset catalog: artwork the app draws a surface with. */
export const appAssets = (target: string) => path.join(REPO, "Sources", target, "Resources", "Assets.xcassets");
/** A feature target's String Catalog, which a caption may quote by key. */
export const appCatalog = (target: string) =>
  path.join(REPO, "Sources", target, "Resources", "Localizable.xcstrings");

/** The studio's device table: store sizes and frames. */
export const DEVICES = path.join(STUDIO, "devices.json");
/** The store copy, one file per locale. */
export const COPY = path.join(STUDIO, "copy");
/**
 * The previews' sound: the one stereo track delivered for them, alone in this folder, which every
 * preview carries. Tracked, since it is made by hand and nothing regenerates it.
 */
export const AUDIO = path.join(STUDIO, "audio");
/**
 * The search asset's sound, as the previews' is theirs: the one stereo track delivered for it,
 * alone in this folder, made to loop at the asset's length. Empty until one is delivered, when the
 * asset carries no sound at all. A folder inside the previews' slot, which counts only files.
 */
export const SEARCH_AUDIO = path.join(AUDIO, "search");
/**
 * The plan reel's sound: the one stereo track delivered for it, alone in this folder, made to loop
 * at the reel's length. Empty until one is delivered, when the reel carries no sound at all.
 */
export const REEL_AUDIO = path.join(AUDIO, "reel");
/**
 * Where the creative assets land: the search asset, <locale>/search-results.mp4, with
 * the cue sheet its sound is made to beside the locales, and the header, <locale>/header.png. Regenerable and ignored.
 */
export const CREATIVE_OUT = path.join(REPO, "marketing", "creative");
/**
 * Where the plan reel lands, <locale>/<creature>-<bezel>-on-<background>.mp4. Regenerable and
 * ignored, like the previews.
 */
export const REELS_OUT = path.join(REPO, "marketing", "social", "reels");
/** The plan reel's copy: <locale>.json, one per locale, apart from the store copy. */
export const REEL_COPY = path.join(COPY, "reels", "plan");
/**
 * Apple's official "Download on the App Store" badge, <locale>.svg, exactly as Apple supplies it
 * for that language. Tracked, since nothing regenerates it.
 */
export const BADGES = path.join(STUDIO, "badges");
/** The bundle's entry point. */
export const ENTRY = path.join(STUDIO, "src", "index.ts");
/** Staging folders: one for Remotion Studio, one per render. Regenerable and ignored. */
export const STAGE = path.join(STUDIO, ".stage");
/**
 * Where the screenshots land, <locale>/<deck>/NN_Name.png: the decks `fastlane metadata` uploads.
 * Regenerable and ignored.
 */
export const OUT = path.join(REPO, "marketing", "screenshots");
/**
 * Where the previews land, <locale>/<set>-01_Preview.mp4, with the cue sheet their sound is made to
 * beside the locales: the previews `fastlane metadata` uploads. Regenerable and ignored.
 */
export const PREVIEWS_OUT = path.join(REPO, "marketing", "previews");
/** The iPhone's bezel artwork, whose own pixel size gives the landing pages' screenshot its height. */
export const IPHONE_BEZEL = path.join(STUDIO, "src", "devices", "iphone-bezel.png");

/**
 * The landing pages' repo, rjlabs.app's, which `npm run web` renders their screenshots into: by
 * default the checkout beside this one, or PIXFIN_WEB_REPO, as `fastlane web_screenshots` finds it.
 */
export const DEFAULT_SITE = process.env.PIXFIN_WEB_REPO ?? path.join(REPO, "..", "RJLabs.Web.RJLabs");
/** Where the site keeps the Pixfin pages' images: <siteLocale>/<frame>.webp, one folder a page. */
export const siteImages = (site: string) => path.join(site, "public", "apps", "pixfin", "img");
/**
 * The site's own map of its pages: each page's locale (`de`, `pt-br`) with the App Store Connect
 * locale it corresponds to, `LOCALE_MAP`, which the studio reads rather than restates.
 */
export const siteLocaleMap = (site: string) => path.join(site, "tools", "pixfin", "storefronts.mjs");
/** The site's page builder, which declares the size the pages draw a screenshot at. */
export const sitePageBuilder = (site: string) => path.join(site, "tools", "pixfin", "build-pages.mjs");
