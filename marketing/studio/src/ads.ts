// The X (Twitter) static ads, as data: three 1:1 images in English, modelled on the static ads
// that have run longest for walking-plan and habit apps on Meta (marketing/research). Each puts a
// question or a promise about the reader's own walking over the app's water, answers it with the
// app's real arithmetic, and ends on one button. No weight-loss claims, ratings or user counts:
// every number is one the app itself works out.
//
// Read by the command line and bundled by webpack, so this file imports nothing at runtime.

import type { TextLine } from "./types";

/** X's square feed image, the size the earlier X ads in marketing/ads/x were made at. */
export const AD_SIZE = 1080;

/** The languages the ads are written in, each its own folder under marketing/ads/x, then one per day. */
export const AD_LANGUAGES = ["en", "ja"] as const;
export type AdLanguage = (typeof AD_LANGUAGES)[number];

/** Bubbles, the app's betta, through the five stages of its ladder. */
export const AD_SPECIES = "betta";
export const AD_STAGES = ["hatchling", "fry", "juvenile", "sub-adult", "mature"] as const;
export type AdStage = (typeof AD_STAGES)[number];


/**
 * The water behind each ad, never with light rays. Still Water is a screenshot's water (06_Glance's,
 * which has none); the screenshots' violet carries twilight shafts the app adds over it, so the
 * violet is a frame of the app's own water take instead (`WaterTakeView`: the live gradient and
 * particles, no rays, no chrome), the one the search asset is drawn on.
 */
export const AD_WATER = {
  /** Still Water, the app's teal for a screen where nothing is chosen yet. */
  still: { kind: "screenshot", frame: "06_Glance" },
  /** Bubbles' own freshwater-drift at its last keyframe, violet in Dark. */
  bubbles: { kind: "take", take: "water-freshwater-violet", deck: "iPad", seconds: 8 },
} as const;

/** A first tank's step budget, and the steps a day the growth ads assume. */
export const AD_FIRST_TANK_STEPS = 40_000;
export const AD_STEPS_A_DAY = 5_000;

/** The chart's rows: averages a week whose plans reach the target on a staircase. */
export const AD_CHART_AVERAGES = [3_000, 4_000, 5_000, 6_000, 7_000] as const;
/** The chart's columns: weeks 1 to 10. */
export const AD_CHART_WEEKS = 10;

const plain = (text: string) => ({ text, highlight: false });
const gold = (text: string) => ({ text, highlight: true });

export type AdKind = "chart" | "growth" | "timeline";

/** Each ad's file in the day's folder, and the water it is drawn on. */
export const ADS: readonly { readonly kind: AdKind; readonly file: string; readonly water: keyof typeof AD_WATER }[] = [
  { kind: "chart", file: "1-chart.png", water: "still" },
  { kind: "growth", file: "2-see-what-happens.png", water: "bubbles" },
  { kind: "timeline", file: "3-first-week.png", water: "bubbles" },
];

type Line = { readonly text: string; readonly highlight: boolean };

export type AdCopy = {
  /** The stage names as the app's own catalog writes them in the language. */
  readonly stageNames: Readonly<Record<AdStage, string>>;
  /** The app's onboarding headline, on one line. */
  readonly tagline: string;
  /** "Day {n}", with the number where the language puts it. */
  readonly day: string;
  readonly chart?: {
    readonly headline: readonly TextLine[];
    readonly rowsLabel: string;
    readonly weekLabel: string;
    readonly note: string;
    readonly source: string;
    readonly button: string;
  };
  readonly growth?: {
    readonly headline: readonly TextLine[];
    readonly subhead: string;
    readonly lines: readonly Line[];
    readonly button: string;
  };
  readonly timeline?: {
    readonly headline: readonly TextLine[];
    readonly rows: readonly { readonly day: number; readonly stage: AdStage; readonly title: string; readonly detail: string }[];
    readonly footnote: string;
    readonly button: string;
  };
};

/** The ads' words in each language. A language renders only the ads it has words for. */
export const AD_COPY: Readonly<Record<AdLanguage, AdCopy>> = {
  en: {
    stageNames: { hatchling: "Hatchling", fry: "Fry", juvenile: "Juvenile", "sub-adult": "Sub-adult", mature: "Mature" },
    tagline: "Walk more. Grow a companion.",
    day: "Day {n}",
    chart: {
      headline: [[plain("How many steps should I walk")], [plain("to reach "), gold("8,000 a day?")]],
      rowsLabel: "Your steps now",
      weekLabel: "Week",
      note: "Your plan starts at your own average plus 500 steps, about 5 minutes of walking, and rises 500 a week.",
      source: "8,000 steps a day: The Lancet Public Health, 2022 (15 studies, 47,471 adults)",
      button: "FIND MY NUMBER",
    },
    growth: {
      headline: [[plain("Walk "), gold("5,000 steps"), plain(" a day")], [plain("and see what happens")]],
      subhead: "Hatchling to fully grown in 8 days",
      lines: [
        { text: "10,000 steps feels impossible?", highlight: true },
        { text: "You don't need it.", highlight: false },
        { text: "Pixfin builds your plan from your own week.", highlight: false },
        { text: "Every step grows your fish.", highlight: true },
      ],
      button: "MEET YOUR FISH",
    },
    timeline: {
      headline: [[plain("Your fish grows")], [gold("every time you walk")]],
      rows: [
        { day: 1, stage: "hatchling", title: "Meet your fish", detail: "Pick it and give it a name." },
        { day: 2, stage: "fry", title: "First stage-up", detail: "Your first 10,000 steps." },
        { day: 4, stage: "juvenile", title: "Halfway there", detail: "20,000 steps in." },
        { day: 8, stage: "mature", title: "Fully grown", detail: "Saved to your collection of 32 species." },
      ],
      footnote: "At 5,000 steps a day. Miss a day? Lose nothing.",
      button: "START WALKING",
    },
  },
  ja: {
    // The stage names and the tagline are the app's ja catalog's (GrowthStage.*, Onboarding.Concept.Tank.Headline).
    stageNames: { hatchling: "ふ化直後", fry: "稚魚", juvenile: "幼体", "sub-adult": "亜成体", mature: "成魚" },
    tagline: "もっと歩こう。相棒を育てよう。",
    day: "{n}日目",
    growth: {
      headline: [[plain("1日"), gold("5,000歩")], [plain("歩くとどうなる？")]],
      subhead: "ふ化から成魚まで8日",
      lines: [
        { text: "1万歩なんて無理？", highlight: true },
        { text: "そんなに歩かなくて大丈夫。", highlight: false },
        { text: "Pixfinはあなたの1週間から\n歩数プランを作ります。", highlight: false },
        { text: "歩くたびに魚が育つ。", highlight: true },
      ],
      button: "魚を育てる",
    },
  },
};
