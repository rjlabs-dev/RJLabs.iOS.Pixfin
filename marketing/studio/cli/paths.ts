import path from "node:path";
import { fileURLToPath } from "node:url";

/** marketing/studio */
export const STUDIO = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");
/** The repository root. */
export const REPO = path.resolve(STUDIO, "..", "..");

/** Where `fastlane screenshots` files its captures: <locale>/<deck>/NN_Name.png. */
export const CAPTURES = path.join(REPO, "fastlane", "screenshots");
/**
 * The art the studio brings: the walkers (walker-<device>.png and walkers.json, made by prepare.py
 * from art/source/) and the Works with Apple Health badge (apple-health-<en|fr>.svg), tracked.
 */
export const ART = path.join(STUDIO, "art");
/** The Snapfile, which owns the locales and the simulators. */
export const SNAPFILE = path.join(REPO, "fastlane", "Snapfile");
/** The app's creature art: <species>/<species>-<stage>.imageset. */
export const CREATURE_ART = path.join(REPO, "Packages", "CreatureArt", "Sources", "CreatureArt", "Resources", "Assets.xcassets");
/** A Swift package target's asset catalog: artwork the app draws a surface with. */
export const appAssets = (target: string) => path.join(REPO, "Sources", target, "Resources", "Assets.xcassets");
/** The Diver target's String Catalog, which frame 2's speech bubble reads Pixfin's line from. */
export const DIVER_CATALOG = path.join(REPO, "Sources", "Diver", "Resources", "Localizable.xcstrings");

/** The studio's device table: store sizes and frames. */
export const DEVICES = path.join(STUDIO, "devices.json");
/** The store copy, one file per locale. */
export const COPY = path.join(STUDIO, "copy");
/** Where the product page header lands, <locale>/header.png. Regenerable and ignored. */
export const CREATIVE_OUT = path.join(REPO, "marketing", "creative");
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
