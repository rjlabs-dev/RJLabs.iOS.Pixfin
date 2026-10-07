// The App Store preview's cut, as data: which take each shot plays and from which of its moments,
// and which caption shows when and where. One timeline makes both previews, the iPhone's and the
// iPad's, each cut from its own device's takes: every moment here is a mark the app wrote while
// the take was recorded (`TakeMark`), so the command line resolves it against that take's own
// marks file, device by device and locale by locale, and the cut lands on what happens on screen
// rather than on a time that holds for one recording.
//
// Read by the command line, which resolves it into frames (cli/preview.ts), so this file imports
// nothing at runtime: Node runs it with its types stripped, and webpack bundles it.

import type { PreviewCaption } from "./designs.ts";

/** The preview's frame rate: the takes' own, and the most App Store Connect takes. */
export const PREVIEW_FPS = 30;

/** Its length in seconds, inside App Store Connect's 15 to 30. */
export const PREVIEW_SECONDS = 24;

/**
 * The poster frame, in seconds of the preview: what the store shows before the preview plays, and
 * where it can't play. The peak of the completion's glow - the bloom's ring drawn round the grown
 * betta, with "Tank complete!" whole above it - about a quarter of a second after the finished
 * screen comes in, on both devices. One time for every preview, as App Store Connect takes it.
 * (Its default, 0:05, is the calm finished tank: the glow has gone, and only sparkles show.)
 */
export const PREVIEW_POSTER_SECONDS = 2.4;

/** A moment of a take: one of the marks it was recorded with, moved by `offset` seconds of the take. */
export type MarkTime = { readonly mark: string; readonly offset?: number };

/**
 * One shot: a take played at its own speed from one of its moments, full screen, until the next
 * shot cuts in (or the preview ends). Cuts are hard.
 */
export type PreviewShot = {
  /** What a caption cue names it by. */
  readonly name: string;
  /** The take it plays (`TAKES`). */
  readonly take: string;
  /** Where it starts, in seconds of the preview. */
  readonly at: number;
  /** The take's moment its first frame shows. */
  readonly from: MarkTime;
  /**
   * A moment the shot must end before. A shot that would run into it starts earlier instead, so
   * it keeps its length and never shows what follows: the firefly's stage-up is its last, and
   * its tank completes a little over a second after the flourish starts.
   */
  readonly endsBefore?: MarkTime;
};

/**
 * A screen the takes show, for where a caption sits on it: the tank growing (`tank`), or the
 * finished tank, under its "Tank complete!" header (`finished`).
 */
export type CaptionPlace = "tank" | "finished";

/** A moment of the preview: a time in seconds of it, or a moment of one of its shots' take. */
export type CueTime = { readonly at: number } | ({ readonly shot: string } & MarkTime);

/** A caption on screen from one moment to another, in a place clear of the app's own words and the creature. */
export type PreviewCaptionCue = {
  readonly caption: PreviewCaption;
  readonly from: CueTime;
  readonly to: CueTime;
  readonly place: CaptionPlace;
};

/**
 * The script, shot by shot, each shot placed by its take's own marks:
 *
 * - `bubbles-complete` (Bubbles on Day 5, one stage short of grown) starts a second before its
 *   stage-up: the walk lands, the bar travels to 40,000 and stops at its line at 1.0, and "Tank
 *   complete!" comes 1.17 s after the stage-up starts.
 * - `bubbles-day3` starts 1.3 s before its stage-up, as the count starts to climb: the bar stops
 *   at 20,000 for the stage-up at 8.5, today's ring closes at 9.8, and Bubbles loops at 10.1.
 * - Each of the three stage-ups starts 0.2 s before its mark: six frames of the creature as it
 *   was, so the change reads, and room for a mark that lands a few frames after the flourish
 *   starts (the frog's did, by six, so its ring is already showing). The firefly's would run into
 *   its tank completing, so it ends before.
 * - The plan page starts half a second before its line starts to climb, on "Your plan: 4,800
 *   steps a day" over an empty chart: the line reaches 8,000 at 17.6, its end pops, and the
 *   finished chart holds for a second before the cut. A longer start was an empty chart for two
 *   seconds; the take leaves the dated words under the chart undrawn, so nothing has to be cut
 *   away before.
 * - The finished tank closes the preview from seven seconds after it completed, when the
 *   celebration has settled into the calm tank.
 */
export const PREVIEW_SHOTS: readonly PreviewShot[] = [
  { name: "walk", take: "bubbles-complete", at: 0, from: { mark: "stageUp", offset: -1 } },
  { name: "dayThree", take: "bubbles-day3", at: 7.2, from: { mark: "stageUp", offset: -1.3 } },
  { name: "frog", take: "stage-up-poison-frog", at: 12, from: { mark: "stageUp", offset: -0.2 } },
  { name: "squid", take: "stage-up-giant-squid", at: 13.2, from: { mark: "stageUp", offset: -0.2 } },
  {
    name: "firefly",
    take: "stage-up-genji-firefly",
    at: 14.4,
    from: { mark: "stageUp", offset: -0.2 },
    endsBefore: { mark: "complete", offset: -0.1 },
  },
  { name: "plan", take: "onboarding-plan", at: 15.6, from: { mark: "planLine", offset: -0.5 } },
  { name: "finished", take: "bubbles-complete", at: 19.2, from: { mark: "complete", offset: 7 } },
];

/**
 * When today's ring closes in `bubbles-day3`, which has no mark of its own: "Goal met" lands a
 * third of a second before the cheer, the frame measured on both devices (125 and 126 of the take,
 * against cheers at 135).
 */
const GOAL_MET: MarkTime = { mark: "cheer", offset: -0.33 };

/** A moment a shot shows that no take marks, with what happens there in the cue sheet's words. */
export type UnmarkedMoment = { readonly shot: string; readonly at: MarkTime; readonly what: string };

/**
 * The moments the preview shows that no take marks, which the cue sheet lists beside the ones
 * the takes do: today's ring closing.
 */
export const PREVIEW_UNMARKED_MOMENTS: readonly UnmarkedMoment[] = [
  { shot: "dayThree", at: GOAL_MET, what: "today's ring closes, its goal met" },
];

/**
 * The app's own sound for each kind of moment a take marks, by its file in the app's audio
 * catalog (Sources/AudioServices/Resources/Audio), which the cue sheet names beside every moment
 * of that kind: the stage-up flourish's on a stage-up, the finished tank's celebration loop, which
 * the app switches to as the tank completes, and the loop-the-loop's on the cheer. The preview's
 * track is made outside the studio and delivered; these tell whoever makes it which of the app's
 * sounds goes where.
 */
export const PREVIEW_MARK_SOUNDS: Readonly<Record<string, string>> = {
  stageUp: "stage-up",
  complete: "tank-complete",
  cheer: "reaction-loop",
};

/**
 * The tempo the preview's music is made at, in beats a minute: the app's own pace of 100 steps a
 * minute. At it a beat is 0.6 s, the cuts that change the music - 7.2, 12.0 and 19.2 s - land on
 * bar lines of four beats, and the preview's 24 s is ten bars. The cue sheet counts bars and beats
 * at it, so the music can be made to the cut.
 */
export const PREVIEW_TEMPO = 100;

/**
 * The captions, in the order they show. "It grew up." leaves before "Tank complete!" comes in
 * under it, since the finished screen's header sits where the growing tank's caption does. The
 * plan page carries none: its title says "Your plan" and the line under it "your usual".
 */
export const PREVIEW_CAPTION_CUES: readonly PreviewCaptionCue[] = [
  { caption: "walked", from: { at: 0 }, to: { shot: "walk", mark: "stageUp" }, place: "tank" },
  {
    caption: "grewUp",
    from: { shot: "walk", mark: "stageUp" },
    to: { shot: "walk", mark: "complete", offset: -0.15 },
    place: "tank",
  },
  { caption: "newStage", from: { at: 7.2 }, to: { shot: "dayThree", ...GOAL_MET }, place: "tank" },
  { caption: "goalMet", from: { shot: "dayThree", ...GOAL_MET }, to: { at: 12 }, place: "tank" },
  { caption: "creatures", from: { at: 12 }, to: { at: 15.6 }, place: "tank" },
  { caption: "companion", from: { at: 19.2 }, to: { at: PREVIEW_SECONDS }, place: "finished" },
];
