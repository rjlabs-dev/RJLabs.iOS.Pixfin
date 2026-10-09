// The App Store search asset, as data: a looping, muted 3:2 video that stands in for the
// screenshots in App Store search on iOS and iPadOS 27 and later (App Store Connect's "Search
// results" creative asset). The gold iPhone on the left plays real takes; three creatures in a
// chain each swim out of the phone, large, and off the right edge, and the next enters from the
// left edge into the phone; the open water around the phone is the journey water of the tank in
// it, live. The command line resolves every moment against the takes' marks (cli/search.ts), as
// it does the preview's.
//
// The chain: Bubbles the moon jellyfish, under the payoff card, then Ember the betta, then Mango
// the poison frog. The only cuts happen while no creature is outside the phone, and the loop
// closes where Bubbles, who opens it, lands in the phone: the last frame runs into the first with
// nothing jumping.
//
// Read by the command line and bundled by webpack, so this file imports nothing at runtime.

import type { MarkTime } from "./timeline.ts";

/** The asset's name to the selectors (`--frame search`). */
export const SEARCH_ASSET = "Search";

/** Its file in each locale's folder: marketing/creative/<locale>/search-results.mp4. */
export const SEARCH_FILE = "search-results.mp4";

/** 30 fps, the takes' own; App Store Connect takes 30 or 60. */
export const SEARCH_FPS = 30;

/**
 * 1920 x 1280, App Store Connect's smallest 3:2 for it: the low end, so a piece of a take drawn
 * outside the phone is drawn at or under its own pixels and stays sharp.
 */
export const SEARCH_SIZE = [1920, 1280] as const;

/**
 * Its length in seconds, inside App Store Connect's 5 to 30: one lap of the chain, from Bubbles
 * landing in the phone to Bubbles landing in it again, seven seconds a creature. A whole frame (669).
 */
export const SEARCH_SECONDS = 22.3;

/**
 * Where the phone and the open water's parts sit, as shares of the canvas. The phone stands on the
 * left, whole, clear of the edges App Store search may clip; the caption, the card and the large
 * creatures use the open water on the right, kept inside the outer 8%.
 */
export const SEARCH_LAYOUT = {
  /** The phone's height, and its centre across and down. */
  phoneHeight: 0.86,
  phoneCenterX: 0.215,
  phoneCenterY: 0.5,
  /** The open water's text area: its centre across, its widest line, and the band it sits in. */
  textCenterX: 0.665,
  textWidth: 0.5,
  captionTop: 0.1,
  captionBottom: 0.38,
  /** The caption's type size before fitting, as a share of the canvas width. */
  captionSize: 0.062,
  /** The payoff card's widest, as a share of the width, and the band its top sits from. */
  cardWidth: 0.44,
  cardTop: 0.09,
  /** The edges nothing important crosses. */
  safe: 0.08,
} as const;

/** A shot of the phone: a take played from one of its moments, from `at` until the next shot's dissolve ends. */
export type SearchShot = {
  readonly name: string;
  /** The take it plays (`TAKES`). */
  readonly take: string;
  /** Where it starts, in seconds of the asset. */
  readonly at: number;
  /** The take's moment its first frame shows. */
  readonly from: MarkTime;
  /** Seconds it dissolves in over, from `at`, over the shot before it. 0 for a shot that opens the asset. */
  readonly dissolve: number;
};

/**
 * The phone's shots. Each tank starts 1.3 s before its creature arrives: half a second of
 * dissolve, then the 0.8 s its creature takes to swim in from the left edge. Bubbles the jellyfish
 * opens the asset already arrived, and her last shot runs to the end, where the loop lands her
 * again. Seven seconds a creature.
 */
export const SEARCH_SHOTS: readonly SearchShot[] = [
  { name: "jellyfish", take: "search-jellyfish", at: 0, from: { mark: "creatureShown" }, dissolve: 0 },
  { name: "betta", take: "search-betta", at: 7, from: { mark: "creatureShown", offset: -1.3 }, dissolve: 0.5 },
  { name: "frog", take: "search-poison-frog", at: 14, from: { mark: "creatureShown", offset: -1.3 }, dissolve: 0.5 },
  { name: "jellyfishAgain", take: "search-jellyfish", at: 21, from: { mark: "creatureShown", offset: -1.3 }, dissolve: 0.5 },
];

/** A stretch of open water: a water take from `at` to `to`, fading in over `fade` seconds. */
export type SearchWater = {
  readonly name: string;
  readonly take: string;
  readonly at: number;
  readonly to: number;
  readonly fade: number;
  /**
   * The water stretch it continues: it plays on from that stretch's last frame, so the water
   * doesn't jump where the loop closes. Absent for one that starts anywhere in its take.
   */
  readonly continues?: string;
};

/**
 * The open water, layered in this order. Bioluminescent drift ends the loop and opens it, one
 * continuous run across the wrap (`continues`); Ember's tank dissolves in on Freshwater's teal and
 * fades to the finished tank's violet over his climb; each dissolve happens while no creature is
 * outside the phone.
 */
export const SEARCH_WATER: readonly SearchWater[] = [
  { name: "deepSeaStart", take: "water-bioluminescent-drift", at: 0, to: 7.5, fade: 0, continues: "deepSeaEnd" },
  { name: "teal", take: "water-freshwater-teal", at: 7, to: 9.5, fade: 0.5 },
  { name: "violet", take: "water-freshwater-violet", at: 8.5, to: 14.5, fade: 1 },
  { name: "floodedForest", take: "water-flooded-forest", at: 14, to: 21.5, fade: 0.5 },
  { name: "deepSeaEnd", take: "water-bioluminescent-drift", at: 21, to: SEARCH_SECONDS, fade: 0.5 },
];

/** A point of the open water, as shares of the canvas, with the sprite's width there as a share of its width. */
export type SearchSpot = { readonly x: number; readonly y: number; readonly width: number };

/**
 * A creature swimming into the phone: the app's sprite at `stage`, from off the left edge to
 * where the app draws it when it arrives (`TakeMark.creatureShown`), over `seconds`, ending on
 * that frame, where the app's own takes over.
 */
export type SearchEntry = {
  readonly shot: string;
  readonly species: string;
  readonly stage: string;
  readonly seconds: number;
  /** Where it comes from, off the left edge. */
  readonly from: SearchSpot;
};

/**
 * A creature swimming out of the phone: the app's sprite at `stage`, from where the app hid it at
 * its stage-up's swap (`TakeMark.creatureHidden`), fading up through the end of the app's own
 * flourish, then out to `large` and off the right edge.
 */
export type SearchExit = {
  readonly shot: string;
  readonly species: string;
  /** The stage it grew into: the take's stage-up must say so. */
  readonly stage: string;
  /** Seconds it takes to reach `large`. */
  readonly grow: number;
  readonly large: SearchSpot;
  /** When it sets off from `large` for the right edge, in seconds of the asset; at once when absent. */
  readonly holdUntil?: number;
  /** Seconds it takes from `large` to off the right edge. */
  readonly leave: number;
  /** Where it ends up, off the right edge. */
  readonly offTo: SearchSpot;
  /** How high it leaps between `large` and leaving, as a share of the height: a frog's hop. */
  readonly hop?: number;
  /** Its gentle life outside: a bob, a tilt and a bell's pulse, each an amplitude, over a period. */
  readonly sway: { readonly bob: number; readonly tilt: number; readonly pulse: number; readonly period: number };
};

export const SEARCH_ENTRIES: readonly SearchEntry[] = [
  { shot: "betta", species: "betta", stage: "sub-adult", seconds: 0.8, from: { x: -0.12, y: 0.5, width: 0.24 } },
  { shot: "frog", species: "poison-frog", stage: "four-limb-tadpole", seconds: 0.8, from: { x: -0.12, y: 0.58, width: 0.22 } },
  { shot: "jellyfishAgain", species: "jellyfish", stage: "sub-adult-medusa", seconds: 0.8, from: { x: -0.12, y: 0.42, width: 0.2 } },
];

export const SEARCH_EXITS: readonly SearchExit[] = [
  {
    // Out to below the payoff card, where she holds while it does and her finished tank plays on
    // in the phone, then off as the card fades, before the cut to Ember at 7 s.
    shot: "jellyfish",
    species: "jellyfish",
    stage: "medusa",
    grow: 1.1,
    large: { x: 0.665, y: 0.72, width: 0.24 },
    holdUntil: 5.9,
    leave: 0.9,
    offTo: { x: 1.22, y: 0.42, width: 0.3 },
    sway: { bob: 0.015, tilt: 0.03, pulse: 0.04, period: 1.6 },
  },
  {
    // Out under the caption, where he swims calmly while his finished tank plays on in the phone,
    // then off before the cut to the frog at 14 s.
    shot: "betta",
    species: "betta",
    stage: "mature",
    grow: 1.1,
    large: { x: 0.665, y: 0.64, width: 0.36 },
    holdUntil: 13,
    leave: 1,
    offTo: { x: 1.25, y: 0.64, width: 0.36 },
    sway: { bob: 0.012, tilt: 0.05, pulse: 0, period: 2.4 },
  },
  {
    shot: "frog",
    species: "poison-frog",
    stage: "froglet",
    grow: 1,
    large: { x: 0.62, y: 0.72, width: 0.28 },
    // Held as the jellyfish is, then off before Bubbles comes back at 21 s.
    holdUntil: 19.9,
    leave: 0.9,
    offTo: { x: 1.22, y: 0.7, width: 0.28 },
    // Kept under the caption, which ends at 0.38 of the height.
    hop: 0.12,
    sway: { bob: 0.008, tilt: 0.06, pulse: 0, period: 1.2 },
  },
];

/**
 * The payoff card: the finished tank's header ("Tank complete!", Bubbles, "Your jellyfish has
 * fully matured.") over its stats, cut from a frame of `take` after it completed, by the regions the
 * screenshot suite records on 04_GrowUp's finished tank. It rises out of the phone from where it
 * sits there and takes the caption's place for a stretch.
 */
export const SEARCH_CARD = {
  shot: "jellyfish",
  take: "search-jellyfish",
  /** The frame it is cut from: settled, the glow gone. */
  from: { mark: "complete", offset: 4 } as MarkTime,
  regions: "04_GrowUp",
  header: ["title", "subtitle"],
  stats: ["stats"],
  /**
   * Points the header is grown by, across and down, so its words keep their room. The regions
   * are 04_GrowUp's betta, so it is grown by more across: "Your jellyfish has fully matured." is
   * longer than the betta's line.
   */
  headerGrow: [30, 10] as const,
  statsGrow: [2, 2] as const,
  /**
   * When it rises, holds and fades, in seconds of the asset: it rises while the caption fades,
   * about 0.8 s after Bubbles breaks out of the phone, and fades as she sets off.
   */
  rise: [2.2, 2.7] as const,
  fade: [5.9, 6.25] as const,
} as const;

/**
 * The caption: the app's own "Walk more. / Grow a companion." - the preview's closing caption
 * (`companion`), quoted from the onboarding tour's first page - with its last line in the gold
 * highlight. Fixed, never per creature. It gives way to the card and comes back as it goes.
 */
export const SEARCH_CAPTION = {
  caption: "companion",
  out: [2.2, 2.45] as const,
  back: [6, 6.4] as const,
} as const;

/**
 * The app's own sound for each kind of moment the cue sheet lists, by its file in the app's audio
 * catalog, beside the preview's (`PREVIEW_MARK_SOUNDS`): the stage-up flourish, and the finished
 * tank's celebration loop as a tank completes.
 */
export const SEARCH_MARK_SOUNDS: Readonly<Record<string, string>> = {
  stageUp: "stage-up",
  complete: "tank-complete",
};
