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
};

/**
 * What every take launches with: a UI-test run, past the onboarding tour, premium - the takes
 * star premium creatures, and a launch that isn't opens on the hard paywall - and recorded, so it
 * opens on the clap and writes its marks.
 */
export const TAKE_LAUNCH: Readonly<Record<string, string>> = {
  "uitest-run": "YES",
  "uitest-complete-onboarding": "YES",
  "uitest-premium-entitlement": "YES",
  "uitest-record-take": "YES",
};

export const TAKES: readonly Take[] = [
  {
    // Bubbles' first tank on Day 5, one stage short of grown: the steps climb from 35,000 to
    // 40,000, the bar stops at its last line for the stage-up, and "Tank complete!" lands. The
    // preview opens on its climb and ends on its finished tank, so it runs on well past the
    // completion.
    name: "bubbles-complete",
    launch: { "uitest-video-shot": "steps-completion", "uitest-video-species": "betta" },
    until: { mark: "complete", after: 12 },
  },
];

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
