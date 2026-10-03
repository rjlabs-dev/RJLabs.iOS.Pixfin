import { existsSync, readdirSync, readFileSync } from "node:fs";
import path from "node:path";
import { COLORSETS } from "./paths.ts";
import { StudioError } from "./repo.ts";

type Appearance = "dark" | "light";

type ColorEntry = {
  idiom?: string;
  appearances?: { appearance: string; value: string }[];
  color?: { "color-space"?: string; components?: Record<string, string> };
};

/**
 * A water family's colours, top to bottom: its `<family>.StopN.colorset`s in stop order,
 * in the given appearance, as CSS colours. Read straight from the app's asset catalog, so
 * the backgrounds can never drift from the water the app draws.
 */
export function waterStops(family: string, appearance: Appearance): string[] {
  const escaped = family.replace(/[.*+?^${}()|[\]\\]/g, "\\$&");
  const pattern = new RegExp(`^${escaped}\\.Stop(\\d+)\\.colorset$`);
  const stops = readdirSync(COLORSETS)
    .map((name) => ({ name, match: pattern.exec(name) }))
    .filter((entry): entry is { name: string; match: RegExpExecArray } => entry.match !== null)
    .sort((a, b) => Number(a.match[1]) - Number(b.match[1]));
  if (stops.length < 2) {
    throw new StudioError(
      `The water "${family}" needs at least two ${family}.StopN colorsets in ${COLORSETS}; found ${stops.length}.`,
    );
  }
  return stops.map(({ name }) => colorset(path.join(COLORSETS, name), appearance));
}

/** One colorset's colour, resolved the way iOS resolves it: the appearance, else Any. */
export function colorset(folder: string, appearance: Appearance): string {
  const file = path.join(folder, "Contents.json");
  if (!existsSync(file)) throw new StudioError(`No colorset at ${folder}.`);
  const colors = (JSON.parse(readFileSync(file, "utf8")) as { colors?: ColorEntry[] }).colors ?? [];
  const universal = colors.filter((entry) => (entry.idiom ?? "universal") === "universal");
  const luminosity = (entry: ColorEntry) =>
    entry.appearances?.find((item) => item.appearance === "luminosity")?.value;
  const plain = (entry: ColorEntry) => (entry.appearances ?? []).length === 0;
  const chosen =
    universal.find((entry) => luminosity(entry) === appearance && entry.appearances?.length === 1) ??
    universal.find(plain);
  if (!chosen?.color?.components) throw new StudioError(`${file} has no universal colour to read.`);
  return css(chosen.color["color-space"] ?? "srgb", chosen.color.components, file);
}

// Xcode writes a component as a fraction ("0.784"), an 8-bit integer ("200") or hex ("0xC8").
function component(value: string | undefined, file: string): number {
  if (value === undefined) throw new StudioError(`${file} is missing a colour component.`);
  const text = value.trim();
  if (/^0x[0-9a-f]+$/i.test(text)) return Number.parseInt(text, 16) / 255;
  if (text.includes(".")) return Number.parseFloat(text);
  const integer = Number.parseInt(text, 10);
  if (Number.isNaN(integer)) throw new StudioError(`${file} has an unreadable component "${value}".`);
  return integer / 255;
}

function css(space: string, components: Record<string, string>, file: string): string {
  const alpha = components.alpha === undefined ? 1 : component(components.alpha, file);
  const gray = components.white !== undefined;
  const [red, green, blue] = gray
    ? Array(3).fill(component(components.white, file))
    : [component(components.red, file), component(components.green, file), component(components.blue, file)];
  if (space === "display-p3") {
    return `color(display-p3 ${[red, green, blue].map((value) => value.toFixed(4)).join(" ")} / ${alpha})`;
  }
  if (!["srgb", "extended-srgb", "gray-gamma-22", "extended-gray"].includes(space)) {
    throw new StudioError(`${file} uses the colour space "${space}", which the studio can't draw.`);
  }
  const byte = (value: number) => Math.round(Math.min(1, Math.max(0, value)) * 255);
  const hex = [red, green, blue].map((value) => byte(value).toString(16).padStart(2, "0")).join("");
  return alpha >= 1 ? `#${hex}` : `rgba(${byte(red)}, ${byte(green)}, ${byte(blue)}, ${alpha})`;
}
