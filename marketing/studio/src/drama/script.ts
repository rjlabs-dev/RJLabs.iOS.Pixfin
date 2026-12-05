// "My girlfriend disappears every night": the whole short as data, in seconds. Jake suspects his
// girlfriend Mia of seeing someone else, follows her out at dusk and finds Gerald, the goldfish Mia
// grows by walking, with Pixfin. The shots, who speaks when, and every sound's cue.

export const FPS = 30;
export const WIDTH = 1080;
export const HEIGHT = 1920;

export type Speaker = "jake" | "mia" | "pixfin";

export const SPEAKERS: Record<Speaker, { name: string; tag: string; ink: string }> = {
  jake: { name: "Jake", tag: "#FF7A59", ink: "#FFFFFF" },
  mia: { name: "Mia", tag: "#20A69A", ink: "#FFFFFF" },
  pixfin: { name: "Pixfin", tag: "#F2B632", ink: "#3A2600" },
};

/** Each line's file (drama/voices/<id>.mp3) and when it starts. */
export const LINES: readonly { id: string; speaker: Speaker; at: number }[] = [
  { id: "line01", speaker: "jake", at: 2.1 }, // Third night in a row. Where are you going?
  { id: "line02", speaker: "mia", at: 5.9 }, // Nowhere! Just... out.
  { id: "line03", speaker: "jake", at: 10.0 }, // Oh, she is NOT getting away with this.
  { id: "line04", speaker: "jake", at: 13.3 }, // She keeps smiling at her phone. I knew it.
  { id: "line05", speaker: "jake", at: 17.35 }, // WHO IS HE?!
  { id: "line06", speaker: "mia", at: 19.4 }, // ...His name is Gerald.
  { id: "line07", speaker: "pixfin", at: 22.3 }, // Hi! I'm Pixfin! Every step Mia walks, Gerald grows.
  { id: "line08", speaker: "mia", at: 27.7 }, // Watch. Just a few more steps...
  { id: "line09", speaker: "mia", at: 31.4 }, // He grew up!
  { id: "line10", speaker: "jake", at: 33.9 }, // ...Can I have one?
  { id: "line11", speaker: "pixfin", at: 36.2 }, // Two walkers now! What will you name yours?
];

export type ShotId =
  | "roomWide"
  | "jakeSofa"
  | "miaDoor"
  | "jakeUp"
  | "street"
  | "parkJump"
  | "miaPhone"
  | "phoneHello"
  | "parkWalk"
  | "phoneStageUp"
  | "jakeAmazed"
  | "nextNight"
  | "endCard";

export const SHOTS: readonly { id: ShotId; from: number; to: number }[] = [
  { id: "roomWide", from: 0, to: 2.0 },
  { id: "jakeSofa", from: 2.0, to: 5.8 },
  { id: "miaDoor", from: 5.8, to: 9.3 },
  { id: "jakeUp", from: 9.3, to: 12.9 },
  { id: "street", from: 12.9, to: 17.2 },
  { id: "parkJump", from: 17.2, to: 19.3 },
  { id: "miaPhone", from: 19.3, to: 21.9 },
  { id: "phoneHello", from: 21.9, to: 27.6 },
  { id: "parkWalk", from: 27.6, to: 30.6 },
  { id: "phoneStageUp", from: 30.6, to: 33.7 },
  { id: "jakeAmazed", from: 33.7, to: 35.6 },
  { id: "nextNight", from: 35.6, to: 39.6 },
  { id: "endCard", from: 39.6, to: 44.0 },
];

export const DURATION = 44.0;

/** One-shot sounds, only for what is seen happening. */
export const CUES: readonly { sound: string; at: number; volume?: number }[] = [
  { sound: "door", at: 9.2 },
  { sound: "hoodie", at: 9.45 },
  { sound: "whoosh", at: 12.75 },
  { sound: "steps", at: 12.95 },
  { sound: "whoosh", at: 17.1, volume: 0.6 },
  { sound: "jump", at: 17.2 },
  { sound: "steps", at: 27.6 },
  { sound: "stage-up", at: 31.05 },
];

/** The ambience under each stretch, looped, faded in and out over `fade` seconds. */
export const BEDS: readonly { sound: string; from: number; to: number; volume?: number; fade?: number }[] = [
  { sound: "room", from: 0, to: 12.9 },
  { sound: "street", from: 12.9, to: 17.2 },
  { sound: "park", from: 17.2, to: 22.3 },
  { sound: "freshwater-drift", from: 21.7, to: 27.8, fade: 0.5 },
  { sound: "park", from: 27.4, to: 30.8 },
  { sound: "freshwater-drift", from: 30.5, to: 33.8, fade: 0.3 },
  { sound: "park", from: 33.6, to: 35.7 },
  { sound: "street", from: 35.6, to: 39.7 },
  { sound: "freshwater-drift", from: 39.5, to: DURATION, volume: 0.8, fade: 0.5 },
];

/** Gerald's steps on the phone, honest to the app: the first tank's 40,000 across four segments. */
export const STEPS = { budget: 40_000, segments: 4, before: 29_880, after: 30_000 };
/** When the bar reaches the stage line and Gerald changes form. */
export const STAGE_UP_AT = 31.05;
