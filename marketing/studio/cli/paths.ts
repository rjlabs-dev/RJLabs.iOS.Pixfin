import path from "node:path";
import { fileURLToPath } from "node:url";

/** marketing/studio */
export const STUDIO = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");
/** The repository root. */
export const REPO = path.resolve(STUDIO, "..", "..");

/** Where `fastlane screenshots` files its captures: <locale>/<deck>/NN_Name.png. */
export const CAPTURES = path.join(REPO, "fastlane", "screenshots");
/** The Snapfile, which owns the locales. */
export const SNAPFILE = path.join(REPO, "fastlane", "Snapfile");
/** SharedUI's asset catalog, which owns the water colours. */
export const COLORSETS = path.join(REPO, "Sources", "SharedUI", "Resources", "Assets.xcassets");
/** A feature target's String Catalog, which a caption may quote by key. */
export const appCatalog = (target: string) =>
  path.join(REPO, "Sources", target, "Resources", "Localizable.xcstrings");

/** The studio's device table: store sizes and frames. */
export const DEVICES = path.join(STUDIO, "devices.json");
/** The store copy, one file per locale. */
export const COPY = path.join(STUDIO, "copy");
/** The bundle's entry point. */
export const ENTRY = path.join(STUDIO, "src", "index.ts");
/** Staging folders: one for Remotion Studio, one per render. Regenerable and ignored. */
export const STAGE = path.join(STUDIO, ".stage");
/** Where renders land until fastlane renders into marketing/ itself. Regenerable and ignored. */
export const OUT = path.join(STUDIO, "out");
