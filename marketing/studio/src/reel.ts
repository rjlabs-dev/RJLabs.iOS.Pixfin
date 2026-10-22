// The plan reel, as data: a 24-second 9:16 Instagram Reel selling the walking plan, readable with
// the sound off, whose last frame loops back into its first. A hook asks how many steps the viewer
// walks; the number lands on an example walker's 4,000; the plan builds week by week from it to
// 8,000; the gold iPhone, pushed in and held there, plays a real take of the companion growing
// through its last two stages; an end
// card with the App Store badge grows its "4,000 -> 8,000" back toward the hook's number.
//
// One reel per combination of creature, the tank journey in the phone (`bezel`), the water behind
// everything (`background`) and the creature's name, each from takes recorded for it
// (`reelTakes`). The command line resolves every moment of the phone's shot against its take's
// marks (cli/reel.ts), as it does the preview's.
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
 * Exactly twenty-four seconds: the hook and the plan take ten and a half of them, the phone ten
 * and a half (two stage-ups and the payoff), the end card three, unhurried, since nothing after
 * them means anything to a viewer who hasn't read the question, its answer and the plan, and a
 * reel that rushes them reads as stress rather than calm.
 */
export const REEL_SECONDS = 24;
export const REEL_FRAMES = Math.round(REEL_SECONDS * REEL_FPS);

/** What a combination is when the command line names none of it. */
export const REEL_DEFAULTS = {
  creature: "jellyfish",
  /** The jellyfish's name, the reel's since the retired search video's. */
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
  /**
   * The phone's headlines sit on its screen, in the place of the app's top row - the name, the
   * day line and the pills, which the take leaves undrawn - and above the creature: their band's
   * top and height as shares of the screen's height, under the status bar.
   */
  tankHeadlineTop: 0.07,
  tankHeadlineHeight: 0.17,
  tankHeadlineSize: 70,
  /** The highest the phone's top may stand. */
  phoneTopMin: 120,
  phoneWidth: 670,
  /** The end card: the creature's centre and width. */
  endCreatureY: 560,
  endCreatureWidth: 380,
  /**
   * Where the pushed-in phone draws the grown creature as its shot ends, measured off a render:
   * the end card's creature starts there, over it, and glides up to its own place.
   */
  endCreatureFromY: 966,
  endCreatureFromWidth: 710,
  /** The outro: the pill, the brand, the tagline and the badge, from this top down. */
  outroTop: 820,
  badgeHeight: 120,
  /** The badge's top: low on the frame, its bottom just clear of Instagram's caption zone. */
  badgeTop: 1390,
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
 * delivered. Every change waits for the one before it to finish, and nothing spins, pops or
 * flashes: the reel sells a calm habit, and its first seconds have to feel like one.
 */
export const REEL_BEATS = {
  // Calm, one thing at a time. The question over a still "?,???" for two seconds; the example
  // rises in under it, no spinning; the two rest together; the question leaves before the
  // answer comes in where it was, and the answer holds.
  hook: 0,
  reveal: 2.0,
  questionOut: 3.5,
  answer: 3.9,
  // The plan: its headline comes in over the example, then the number steps calmly to the plan's
  // middle and to its target, which holds.
  planIn: 6.2,
  planMid: 7.3,
  planGoal: 8.6,
  // The target is the payoff: it holds well over a second before the phone comes in.
  // The phone, ten and a half seconds: two and a half under its first headline at rest, five
  // under the second for the walk and its two stage-ups, and three under the payoff, "Tank
  // complete!", for its celebration to play out.
  tankIn: 10.5,
  // The end card is the outro, three seconds: the creature, the pill, the name and the badge,
  // its last half second growing the pill back toward the hook.
  endIn: 21,
  outro: 21,
  loopBack: 23.5,
} as const;

export type ReelBeat = keyof typeof REEL_BEATS;

/**
 * The hand-off from the phone to the end card, from `REEL_BEATS.endIn`: the phone fades out as the
 * end card's creature, drawn over the phone's own, glides up to its place. No cut.
 */
export const REEL_HANDOFF_SECONDS = 1;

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
 * The phone's shot: its take played from a moment of it, from `REEL_BEATS.tankIn` to
 * `REEL_BEATS.endIn`. From 7.5 s before the tank completes, so the creature rests under the first
 * headline, the walk and its two stage-ups play under the second, and "Tank complete!" arrives
 * with the third.
 */
export const REEL_SHOT: { readonly from: MarkTime } = { from: { mark: "complete", offset: -7.5 } };

/**
 * The phone's push-in, under its first headline and held to the end of the shot: until its screen
 * IS the reel's frame - the screen's width the frame's, `overscan` pixels past each side so no
 * hairline of bezel shows, and its top `screenTop` pixels above the frame's, which takes the status
 * bar off the top and the tab bar off the bottom. How long it takes.
 */
export const REEL_PHONE_ZOOM = { inSeconds: 1.6, overscan: 4, screenTop: -207 } as const;

/** A caption in the reel: an id in the copy, and when it comes in. Each shows until the next. */
export type ReelCaption = {
  readonly copy: ReelCopyKey;
  readonly at: number | MarkTime;
  /**
   * The take's mark whose moments this caption announces, every one of which has to land while it
   * shows - at least `announce` seconds after it comes in (`REEL_ANNOUNCE` by default), so the
   * words are read first - or the reel fails rather than being cut around it.
   */
  readonly shows?: string;
  readonly announce?: number;
};

/** How long a phone headline is up before the moment it announces. */
export const REEL_ANNOUNCE = 0.4;

/**
 * The plan's one headline, for all of it, and the phone's headlines. The plan says one thing at a
 * time: the headline, and the hook's own number counting up with its week under it.
 */
export const REEL_PLAN_CAPTIONS: readonly ReelCaption[] = [{ copy: "planHeadline", at: REEL_BEATS.planIn }];
/**
 * The phone's three headlines, each fading out before the next comes in: the first two and a half
 * seconds, the second over both stage-ups, and the last, the payoff, from the moment the tank
 * completes until the phone's beat ends. It arrives with "Tank complete!", in the place of its own
 * header, which the take leaves undrawn.
 */
export const REEL_TANK_HEADLINES: readonly ReelCaption[] = [
  { copy: "meet", at: REEL_BEATS.tankIn },
  { copy: "grows", at: REEL_BEATS.tankIn + 2.5, shows: "stageUp" },
  { copy: "grownUp", at: { mark: "complete" } },
];

/** The copy's keys, and the placeholders each must carry (and no others). */
export const REEL_COPY_KEYS = {
  hook: [],
  answer: [],
  example: [],
  planHeadline: [],
  weekLabel: ["week"],
  goalLabel: ["week"],
  meet: [],
  grows: ["name"],
  grownUp: [],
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

/** How many stages the phone's take grows its creature, the last of them its last. */
export const REEL_STAGE_UPS = 2;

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
 * The phone's take: the creature in its tank journey under its name, two stages short of grown
 * (a jellyfish's young medusa), one walk counting up from today's 1,100 across its last two growth
 * lines, the second of which grows it into its last stage and completes the tank. The shot
 * (`steps-goal`) places the first line at three tenths of the climb and the last at its end; the
 * walker's week sets today's 4,500 goal, and the tank runs back as many days as its 40,000 steps
 * take at that pace. The line under the bar is left out, since a 4,500 goal would have it name a
 * weekday, and so is the top row, where the reel's headlines go, and the completed screen's stats
 * and "Start a new tank" button, since the reel ends on the grown creature alone.
 */
export function reelTankTake(combination: ReelCombination): Take {
  return {
    name: `reel-${combination.creature}-${combination.bezel}-${slug(combination.name)}-${REEL_STAGE_UPS}up`,
    launch: {
      "uitest-complete-onboarding": "YES",
      "uitest-video-shot": "steps-goal",
      "uitest-video-species": combination.creature,
      "uitest-video-journey": combination.bezel,
      "uitest-video-name": combination.name,
      "uitest-video-crossing": "last",
      "uitest-video-crossings": String(REEL_STAGE_UPS),
      // Seconds at rest before the walk: the shot opens on that rest, under its first headline.
      "uitest-video-hold": "3.4",
      "uitest-video-climb": "2.4",
      "uitest-video-week-average": String(REEL_WALKER.weekAverage),
      "uitest-video-today-steps": String(REEL_WALKER.todaySteps),
      "uitest-video-no-projection": "YES",
      // The headlines go where the app's top row is, so the take leaves it undrawn.
      "uitest-video-no-top-row": "YES",
      "uitest-video-no-completion-footer": "YES",
    },
    until: { mark: "complete", after: 4.5 },
    decks: ["iPhone"],
    checksDayLine: false,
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
