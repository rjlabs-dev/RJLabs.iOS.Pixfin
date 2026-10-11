// The takes the App Store preview is cut from. Each is a state the app seeds and then plays out
// by itself - a walk climbing the steps bar, a creature growing up - recorded by `npm run record`
// on each device that has a preview, in each locale, in slow motion and sped back up, and filed
// as fastlane/takes/<locale>/<deck>/<take>.mp4 with the moments it is cut on beside it, in
// <take>.json.
//
// Read by the command line, to record them, and by the bundle, to cut the preview from them, so
// this file imports nothing: Node runs it with its types stripped, and webpack bundles it.

/** One take: what the app launches into, and the moment that ends it. */
export type Take = {
  /** Its name: the file it is filed as, and how a selector finds it. */
  readonly name: string;
  /**
   * The launch arguments that set it up, keyed by the app's own launch keys without their dash
   * (`UITestLaunchArgument` and `UITestLaunchValue` raw values): a flag takes "YES". On top of
   * `TAKE_LAUNCH`, which every take gets, and of the time scale and the locale, which are the
   * recorder's to give.
   */
  readonly launch: Readonly<Record<string, string>>;
  /**
   * The mark the take runs until - one the app writes (`TakeMark`) - and how many seconds of the
   * take run on past it.
   */
  readonly until: { readonly mark: string; readonly after: number };
  /** The longest the take may run, in seconds, waiting for its `until` mark. 60 when absent. */
  readonly limit?: number;
  /**
   * The decks it is recorded on, by deck folder: every deck with a preview when absent. The
   * search asset's tanks play in its phone, the iPhone's, and its open water is filmed on the
   * iPad, the widest screen there is.
   */
  readonly decks?: readonly string[];
  /**
   * The same in every locale - no words, no numbers - so recorded once, in whichever locale a run
   * reaches first, and filed as <takes>/shared/<deck>/<take>.mp4 for every locale to read.
   */
  readonly shared?: boolean;
  /**
   * False for a take that draws no day line (the plan reel's, which leaves the tank's top row
   * undrawn), whose stage-up mark can't be checked against the picture.
   */
  readonly checksDayLine?: boolean;
};

/**
 * What every take launches with: a UI-test run, premium - the takes star premium creatures, and
 * a launch past the tour that isn't opens on the hard paywall - and recorded, so it opens on the
 * clap and writes its marks.
 */
export const TAKE_LAUNCH: Readonly<Record<string, string>> = {
  "uitest-run": "YES",
  "uitest-premium-entitlement": "YES",
  "uitest-record-take": "YES",
};

/**
 * What a take in the app past the onboarding tour launches with: every take but the plan page's,
 * which opens the tour. Not part of `TAKE_LAUNCH` because a flag can't be switched off again: the
 * app reads a flag's presence as on, whatever value follows it.
 */
const PAST_THE_TOUR = { "uitest-complete-onboarding": "YES" } as const;

/**
 * What a take's walk launches with: two seconds of the take from the launch before it arrives,
 * and all at once (a climb of 0 s), the way a walk taken away from the app arrives on a return.
 * The steps bar then travels to it at its own pace, a growth segment every two seconds. The
 * recorder films from before the launch and the clap comes down within about half a second of
 * the take, so two seconds is a beat of the tank at rest before the action.
 */
const WALK_AT_ONCE = { "uitest-video-hold": "2", "uitest-video-climb": "0" } as const;

/**
 * What a search-asset tank launches with on top: its creature leaves the app at the stage-up's
 * swap (`uitest-video-creature-leaves`). Each take adds when its creature arrives.
 */
const SEARCH_HIDING = { "uitest-video-creature-leaves": "YES" } as const;

export const TAKES: readonly Take[] = [
  {
    // Bubbles' first tank on Day 5, one stage short of grown: 5,000 steps arrive, the bar travels
    // from 35,000 to 40,000 in a second, stops at its last line for the stage-up, and "Tank
    // complete!" lands. The preview opens on its climb and ends on its finished tank, so it runs
    // on well past the completion.
    name: "bubbles-complete",
    launch: { ...PAST_THE_TOUR, "uitest-video-shot": "steps-completion", "uitest-video-species": "betta", ...WALK_AT_ONCE },
    until: { mark: "complete", after: 12 },
  },
  {
    // Bubbles' first tank on Day 3, back from a walk: one walk counts up over three seconds,
    // crossing 20,000 a little under a second in, where the bar stops for the stage-up to
    // juvenile, then closing today's ring; the bar comes to rest and Bubbles loops the loop. The
    // shot places both crossings along the climb, so it needs one (`VideoShot.stepsGoal`).
    name: "bubbles-day3",
    launch: {
      ...PAST_THE_TOUR,
      "uitest-video-shot": "steps-goal",
      "uitest-video-species": "betta",
      "uitest-video-hold": "2",
      "uitest-video-climb": "3",
    },
    until: { mark: "cheer", after: 3 },
  },
  // Three creatures' biggest stage-ups, each over its own water, for a second apiece of the
  // preview: the stage-up mark is the flourish starting, and it runs on past it.
  {
    // Four-limb tadpole to froglet: beige tadpole to a black, orange and turquoise frog, over the
    // Amazon's flooded forest. The frog's last line short of grown, which a morph shot aims at;
    // its walk goes on past the line, so the bar moves again once the flourish has played.
    name: "stage-up-poison-frog",
    launch: { ...PAST_THE_TOUR, "uitest-video-shot": "steps-morph", "uitest-video-species": "poison-frog", ...WALK_AT_ONCE },
    until: { mark: "stageUp", after: 3 },
  },
  {
    // Juvenile to sub-adult: a clear squid turning red, over the deep sea's navy descent. Its
    // last line short of grown too.
    name: "stage-up-giant-squid",
    launch: { ...PAST_THE_TOUR, "uitest-video-shot": "steps-morph", "uitest-video-species": "giant-squid", ...WALK_AT_ONCE },
    until: { mark: "stageUp", after: 3 },
  },
  {
    // Pupa to the winged adult, among the fireflies of firefly dusk, its own journey rather than
    // its theme's default. Its last line, so the tank completes about a second after the
    // flourish starts.
    name: "stage-up-genji-firefly",
    launch: {
      ...PAST_THE_TOUR,
      "uitest-video-shot": "steps-completion",
      "uitest-video-species": "genji-firefly",
      "uitest-video-journey": "firefly-dusk",
      ...WALK_AT_ONCE,
    },
    until: { mark: "stageUp", after: 3 },
  },
  {
    // The onboarding tour's plan page, for Bubbles: "Your plan: 4,800 steps a day" over a usual
    // 4,300, at rest for two seconds of the take (`VideoShot.planLineHold`), then the line
    // climbing to 8,000 a day, its end popping a second and a half later. The words under the
    // chart name a date, so the take leaves them undrawn. It opens the tour, so it carries no
    // `PAST_THE_TOUR`.
    name: "onboarding-plan",
    launch: { "uitest-video-shot": "plan", "uitest-onboarding-page": "plan" },
    until: { mark: "planLine", after: 4 },
  },
  // The App Store search asset's takes (src/search.ts): three tanks whose creature is hidden for
  // the spans the studio's own copy of its sprite swims in and out of the phone, and the open
  // water around the phone. The tanks are the preview's, with the hiding on top, so they are takes
  // of their own: the preview plays the creature in the app.
  {
    // The moon jellyfish Bubbles over bioluminescent drift, a sub-adult medusa a half segment
    // short of its last line: it grows into a medusa and its tank completes, which plays on in
    // the phone while the medusa holds outside it. It opens the asset already arrived, so it runs
    // on long enough for seven seconds from its arrival.
    name: "search-jellyfish",
    launch: {
      ...PAST_THE_TOUR,
      "uitest-video-shot": "steps-completion",
      "uitest-video-species": "jellyfish",
      "uitest-video-journey": "bioluminescent-drift",
      "uitest-video-name": "Bubbles",
      ...WALK_AT_ONCE,
      ...SEARCH_HIDING,
      "uitest-video-creature-arrives": "1.7",
    },
    until: { mark: "complete", after: 7 },
    decks: ["iPhone"],
  },
  {
    // bubbles-complete's tank, its betta named Ember rather than the screenshots' Bubbles: hidden
    // until 1.7 s - a second before the stage-up - and hidden again at the stage-up's swap, when
    // grown Ember swims out of the phone under the payoff card cut from this take.
    name: "search-betta",
    launch: {
      ...PAST_THE_TOUR,
      "uitest-video-shot": "steps-completion",
      "uitest-video-species": "betta",
      "uitest-video-name": "Ember",
      ...WALK_AT_ONCE,
      ...SEARCH_HIDING,
      "uitest-video-creature-arrives": "1.7",
    },
    until: { mark: "complete", after: 6 },
    decks: ["iPhone"],
  },
  {
    // stage-up-poison-frog, named Mango: the four-limb tadpole arrives a second before it grows
    // into a froglet, which leaps out of the phone and holds outside it while the tank plays on.
    name: "search-poison-frog",
    launch: {
      ...PAST_THE_TOUR,
      "uitest-video-shot": "steps-morph",
      "uitest-video-species": "poison-frog",
      "uitest-video-name": "Mango",
      ...WALK_AT_ONCE,
      ...SEARCH_HIDING,
      "uitest-video-creature-arrives": "1.3",
    },
    until: { mark: "stageUp", after: 7 },
    decks: ["iPhone"],
  },
  // The open water beside the phone, one take for each water the asset shows: the journey of the
  // tank in the phone, without its light rays, live, laid out landscape on the iPad's screen.
  // Freshwater twice: at its first keyframe, the teal the loop opens on, and at its last, the
  // violet of the finished tank, which the opening fades to across the climb.
  waterTake("water-freshwater-teal", "freshwater-drift", 0),
  waterTake("water-freshwater-violet", "freshwater-drift", 1),
  waterTake("water-bioluminescent-drift", "bioluminescent-drift", 1),
  waterTake("water-flooded-forest", "flooded-forest", 0.85),
];

/**
 * A water take: `journey`'s water at `progress`, for twelve seconds of the take. Water has no words
 * in it, so one recording serves every locale.
 */
function waterTake(name: string, journey: string, progress: number): Take {
  return {
    name,
    launch: { "uitest-video-water": journey, "uitest-video-water-progress": String(progress) },
    until: { mark: "water", after: 12 },
    decks: ["iPad"],
    shared: true,
  };
}

/** Whether `take` is recorded on the deck `deck`. */
export const takeIsFor = (take: Take, deck: string) => take.decks === undefined || take.decks.includes(deck);

/** A take's longest wait for its `until` mark, in seconds of the take. */
export const takeLimit = (take: Take) => take.limit ?? 60;

/** A moment in a recorded take: a mark the app wrote, in seconds from the take's first frame. */
export type TakeMoment = {
  readonly mark: string;
  readonly time: number;
  /** What the mark carries: the stage a stage-up grows the creature into. */
  readonly detail?: string;
};

/**
 * A recorded take's marks file, fastlane/takes/<locale>/<deck>/<take>.json, beside its video.
 * The video starts on the frame that replaced the clap, which is time 0, and runs at `fps`.
 */
export type RecordedTake = {
  readonly take: string;
  readonly locale: string;
  readonly deck: string;
  /** The video's size in pixels: the simulator's screen. */
  readonly size: readonly [number, number];
  readonly fps: number;
  /** Its length in seconds. */
  readonly duration: number;
  /** How many times slower than real time the app ran while it was recorded. */
  readonly timeScale: number;
  /** Every mark from the take's first frame on, in order. */
  readonly marks: readonly TakeMoment[];
};
