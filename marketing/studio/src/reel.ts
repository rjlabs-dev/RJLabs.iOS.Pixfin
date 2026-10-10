// The plan reel, as data: a 15-second 9:16 Instagram Reel selling the walking plan, readable with
// the sound off, whose last frame loops back into its first. A hook asks how many steps the viewer
// walks; the number lands on an example walker's 4,000; the plan builds week by week from it to
// 8,000; the gold iPhone plays a real take of the companion growing as today's walk closes; an end
// card with the App Store badge grows its "4,000 -> 8,000" back toward the hook's number.
//
// One reel per combination of creature, the tank journey in the phone (`bezel`), the water behind
// everything (`background`) and the creature's name, each from takes recorded for it
// (`reelTakes`). The command line resolves every moment of the phone's shot against its take's
// marks (cli/reel.ts), as it does the preview's and the search asset's.
//
// Read by the command line and bundled by webpack, so this file imports nothing at runtime.

import type { Take } from "./takes.ts";
import type { MarkTime } from "./timeline.ts";

/** The reel's name to the command line and Remotion Studio. */
export const REEL_ASSET = "PlanReel";

/** 30 fps, the takes' own. */
export const REEL_FPS = 30;

/** 1080 x 1920, Instagram's Reel. */
export const REEL_SIZE = [1080, 1920] as const;

/**
 * Exactly fifteen seconds: the hook takes five of them, since nothing after it means
 * anything to a viewer who hasn't read the question and its answer.
 */
export const REEL_SECONDS = 15;
export const REEL_FRAMES = REEL_SECONDS * REEL_FPS;

/** What a combination is when the command line names none of it. */
export const REEL_DEFAULTS = {
  creature: "jellyfish",
  /** The search asset's name for its jellyfish. */
  name: "Bubbles",
  /** Still Water: the app's own teal, the water of every screen where nothing is chosen yet. */
  background: "still-water",
  /** The jellyfish's tank journey; any other creature defaults to its theme's own. */
  jellyfishBezel: "bioluminescent-drift",
} as const;

/**
 * The example walker: the steps a day their week before averages, which the hook lands on and
 * labels as an example, and the steps today already holds when the phone's shot opens. The app
 * sets this walker its own goal (`DailyWalkGoal`, the average plus its stretch): 4,500, the plan's
 * week 1 and the goal today's ring closes on.
 */
export const REEL_WALKER = { weekAverage: 4_000, todaySteps: 1_100 } as const;

/**
 * Where everything sits, in canvas pixels. Instagram draws its own UI over the bottom fifth and
 * over the right 15% from 40% of the height down, so nothing that has to be read goes there.
 */
export const REEL_LAYOUT = {
  /** The left edge every left-aligned caption starts at, and the widest centred text may run. */
  margin: 76,
  centredWidth: 740,
  /** Instagram's zones. */
  bottomZoneTop: 1536,
  rightZoneLeft: 918,
  rightZoneTop: 768,
  /** The hook: its question's top, and the centre of its number. */
  hookTop: 520,
  hookNumberY: 900,
  hookQuestionSize: 84,
  hookNumberSize: 290,
  /**
   * The plan: its headline where the question was, and a row of bars under the counting number
   * and its week, kept left of Instagram's buttons and clear of its caption zone.
   */
  planHeadlineSize: 76,
  chartLeft: 170,
  chartRight: 880,
  chartTop: 1250,
  chartBottom: 1480,
  /** The phone's shot: its headline's band, the phone's width, and the close-up. */
  tankHeadlineTop: 110,
  tankHeadlineBottom: 290,
  tankHeadlineSize: 78,
  phoneWidth: 670,
  /** The close-up's size over the phone's own drawing of the panel. */
  panelZoom: 1.85,
  /**
   * The close-up's bottom edge, as a share of the frame's WIDTH, above the frame's bottom: just
   * clear of Instagram's caption zone.
   */
  panelBottomOverWidth: 0.36,
  /** The least gap between the phone's headlines and the phone. */
  phoneGap: 20,
  /** The end card: the creature's centre and width, the headline, the line under it. */
  endCreatureY: 520,
  endCreatureWidth: 520,
  endHeadlineTop: 760,
  endHeadlineSize: 80,
  endLineSize: 40,
  /** The outro: the pill, the brand, the tagline and the badge, from this top down. */
  outroTop: 820,
  badgeHeight: 120,
} as const;

/**
 * How dark the navy laid over the water is, by beat: the static ad's navy over live water, dark
 * enough under the chart and the type that they read as the ad does, lighter behind the phone.
 */
export const REEL_SCRIM = { navy: "#16283A", text: 0.62, phone: 0.38 } as const;

/** The reel's colours, the static ad's. */
export const REEL_COLORS = {
  card: "#1F3448",
  cardGreen: "#1F4A37",
  bar: "#2F6F8F",
  green: "#7FDFA8",
  gold: "#FFD45E",
  white: "#FFFFFF",
  soft: "#9FB0C0",
} as const;

/**
 * The beats, in seconds of the reel, by name: what a cue sheet is made to once a track is
 * delivered. The hook holds its question alone for 1.5 s and its answer for 2 s, since a viewer
 * has to read it before the answer means anything; the weeks then rise one a beat, quicker as
 * they go, to fit the plan in before the phone's shot.
 */
export const REEL_BEATS = {
  // The question on its own for a second and a half, over a still "?,???"; it stays up while
  // the digits spin, and they land left to right on the example by 3 s.
  hook: 0,
  spinStart: 1.5,
  landStart: 2.5,
  landed: 3.0,
  // The answer holds for two seconds.
  answer: 3.0,
  // The plan, four seconds: its headline comes in over the example, then the number steps
  // calmly to the plan's middle and to its target, which holds.
  planIn: 5.0,
  planMid: 6.0,
  planGoal: 7.3,
  tankIn: 9.0,
  endIn: 13.0,
  outro: 13.9,
  loopBack: 14.45,
} as const;

export type ReelBeat = keyof typeof REEL_BEATS;

/**
 * The plan's steps after the example, each at a beat and a week of the plan: the number shows
 * that week's goal. A few calm steps rather than a count, which reads as noise. The last is the
 * plan's last week, its target.
 */
export const REEL_PLAN_STEPS: readonly { readonly beat: ReelBeat; readonly week: number }[] = [
  { beat: "planMid", week: 4 },
  { beat: "planGoal", week: 8 },
];

/**
 * The phone's shot: its take played from a moment of it, so the cheer lands at a fixed second of
 * the reel, from `REEL_BEATS.tankIn` to `REEL_BEATS.endIn`.
 */
export const REEL_SHOT: { readonly from: MarkTime } = { from: { mark: "cheer", offset: -3.2 } };

/**
 * Where the take's stage-up may land in the reel, in seconds: inside the shot, after the opening
 * beat of the young creature and before today's ring has to close. A take whose own pace puts it
 * elsewhere fails the reel rather than being cut around.
 */
export const REEL_STAGE_UP_WINDOW = [9.6, 11.6] as const;

/** A caption in the reel: an id in the copy, and when it comes in. Each shows until the next. */
export type ReelCaption = {
  readonly copy: ReelCopyKey;
  readonly at: number | MarkTime;
};

/**
 * The plan's one headline, for all of it, and the phone's headlines. The plan says one thing at a
 * time: the headline, and the hook's own number counting up with its week under it.
 */
export const REEL_PLAN_CAPTIONS: readonly ReelCaption[] = [{ copy: "planHeadline", at: REEL_BEATS.planIn }];
export const REEL_TANK_HEADLINES: readonly ReelCaption[] = [
  { copy: "meet", at: REEL_BEATS.tankIn },
  { copy: "grows", at: { mark: "stageUp", offset: -0.7 } },
  { copy: "celebrates", at: { mark: "cheer", offset: -0.4 } },
];

/** The copy's keys, and the placeholders each must carry (and no others). */
export const REEL_COPY_KEYS = {
  hook: [],
  answer: [],
  stepsADay: [],
  example: [],
  planHeadline: ["rise"],
  weekLabel: ["week"],
  goalLabel: ["week"],
  meet: [],
  grows: ["name"],
  celebrates: [],
  endHeadline: [],
  endLine: [],
  tagline: [],
  pill: ["start", "target"],
} as const satisfies Record<string, readonly string[]>;

export type ReelCopyKey = keyof typeof REEL_COPY_KEYS;

/** A combination, as the command line resolves its flags. */
export type ReelCombination = {
  readonly creature: string;
  readonly name: string;
  readonly background: string;
  readonly bezel: string;
};

/** A name as a take's file name has it: lowercase letters and digits joined by hyphens. */
export const slug = (value: string) =>
  value
    .normalize("NFKD")
    .replace(/[̀-ͯ]/g, "")
    .toLowerCase()
    .replace(/[^a-z0-9]+/g, "-")
    .replace(/^-|-$/g, "") || "x";

/** Its output file, in <out>/<locale>/: the name is not part of it. */
export const reelFileName = (combination: ReelCombination) =>
  `${combination.creature}-${combination.bezel}-on-${combination.background}.mp4`;

/**
 * The phone's take: the creature in its tank journey under its name, on Day 3, one walk counting
 * up from today's 1,100 across a real growth line and today's 4,500 goal, then the cheer. The
 * shot (`steps-goal`) places the line at three tenths of the climb and the goal at five sixths;
 * the walker's week sets the goal; the line under the bar is left out, since a 4,500 goal would
 * have it name a weekday.
 */
export function reelTankTake(combination: ReelCombination): Take {
  return {
    name: `reel-${combination.creature}-${combination.bezel}-${slug(combination.name)}`,
    launch: {
      "uitest-complete-onboarding": "YES",
      "uitest-video-shot": "steps-goal",
      "uitest-video-species": combination.creature,
      "uitest-video-journey": combination.bezel,
      "uitest-video-name": combination.name,
      "uitest-video-hold": "2",
      "uitest-video-climb": "2.4",
      "uitest-video-week-average": String(REEL_WALKER.weekAverage),
      "uitest-video-today-steps": String(REEL_WALKER.todaySteps),
      "uitest-video-no-projection": "YES",
    },
    until: { mark: "cheer", after: 1.5 },
    decks: ["iPhone"],
  };
}

/**
 * The water behind everything: `journey` at its first keyframe - or a scene that belongs to no
 * journey, Still Water by default - live with its own particles, laid out upright on the iPhone's
 * screen, from a second after it came up: the reel plays its whole length of it, and crossfades
 * its last second into the second before its first. No words,
 * so one recording serves every locale.
 */
export function reelWaterTake(journey: string): Take {
  return {
    name: `water-portrait-${journey}`,
    launch: { "uitest-video-water": journey, "uitest-video-water-progress": "0", "uitest-video-water-portrait": "YES" },
    until: { mark: "water", after: REEL_WATER.startAfterMark + REEL_SECONDS + 1 },
    decks: ["iPhone"],
    shared: true,
  };
}

/** The water's crossfade at the loop, in seconds, and where it is played from in its take. */
export const REEL_WATER = { loopFade: 1, startAfterMark: 2 } as const;
