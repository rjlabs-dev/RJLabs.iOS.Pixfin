// What the studio knows how to make. Read by the command line (to stage the captures each
// design draws and to check the copy) and by the bundle (to lay the designs out), so this
// file imports nothing: Node runs it with its types stripped, and webpack bundles it.

/**
 * One screenshot design, keyed by the frame name the screenshot suite gives its capture.
 * The suite owns which frames are captured; this owns how each one is drawn. A capture
 * with no design here is reported and skipped, never shipped bare.
 */
export type ScreenshotDesign = {
  /** The capture's name on disk (`NN_Name`), and the name of the screenshot it becomes. */
  readonly frame: string;
  /**
   * The water behind the device: a colour family in SharedUI's asset catalog, drawn from
   * its `.StopN` colorsets top to bottom, the way the app's own water gradient is.
   */
  readonly water: string;
  /**
   * A capture drawn in this frame's place until the suite captures the frame itself.
   * The frame's own capture wins whenever it is on disk.
   */
  readonly standIn?: string;
};

export const SCREENSHOT_DESIGNS: readonly ScreenshotDesign[] = [
  {
    frame: "01_Walk",
    // Bubbles is a Freshwater betta, so frame 1 sits on Freshwater's water.
    water: "Theme.Freshwater",
    // The suite still captures the old hero tank under this name. Remove the stand-in
    // once it captures 01_Walk.
    standIn: "01_Hero",
  },
];

/**
 * The App Preview's captions, in the order the timeline shows them. Every locale's copy
 * file carries each one.
 */
export const PREVIEW_CAPTIONS = [
  "walked",
  "grewUp",
  "newStage",
  "goalMet",
  "creatures",
  "companion",
] as const;

export type PreviewCaption = (typeof PREVIEW_CAPTIONS)[number];

/** The appearance every capture and every water background is drawn in. */
export const APPEARANCE = "dark" as const;
