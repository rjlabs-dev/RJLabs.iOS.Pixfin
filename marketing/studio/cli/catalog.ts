// What the plan reel reads out of the app's own sources rather than restating: which species and
// journeys there are, which theme each belongs to, each species' growth stages and its theme's
// default journey, and the walking plan's arithmetic. A source that stops reading the way this
// expects fails by name, never silently.

import { readFileSync } from "node:fs";
import path from "node:path";
import { REPO } from "./paths.ts";
import { StudioError } from "./repo.ts";

const SPECIES = path.join(REPO, "Sources", "AppDependencies", "SpeciesRepository.swift");
const JOURNEYS = path.join(REPO, "Sources", "AppDependencies", "JourneyRepository.swift");
const DAILY_WALK = path.join(REPO, "Sources", "Progression", "DailyWalk.swift");
const PLAN = path.join(REPO, "Sources", "Progression", "WalkPlanProjection.swift");
const AMBIENT = path.join(REPO, "Sources", "SharedUI", "AmbientScene.swift");

export type CatalogSpecies = { readonly id: string; readonly theme: string; readonly stages: readonly string[] };
export type CatalogJourney = { readonly id: string; readonly theme: string };

export type Catalog = {
  readonly species: ReadonlyMap<string, CatalogSpecies>;
  readonly journeys: ReadonlyMap<string, CatalogJourney>;
  /** Each theme's default journey, by its id. */
  readonly defaults: ReadonlyMap<string, string>;
  /** The scenes that belong to no journey (`AmbientScene`): Still Water, the app's teal, and the rest. */
  readonly ambient: ReadonlySet<string>;
};

const shown = (file: string) => path.relative(REPO, file);

/** The app's species and journey catalogs. */
export function readCatalog(): Catalog {
  const speciesSource = readFileSync(SPECIES, "utf8");
  // Each `private static let xStages: [GrowthStage] = [ GrowthStage(id: "...", ...), ... ]`.
  const ladders = new Map<string, string[]>();
  for (const match of speciesSource.matchAll(/static let (\w+): \[GrowthStage\] = \[([\s\S]*?)\n\s*\]/g)) {
    const ids = [...(match[2] as string).matchAll(/GrowthStage\(id: "([^"]+)"/g)].map((stage) => stage[1] as string);
    ladders.set(match[1] as string, ids);
  }
  const species = new Map<string, CatalogSpecies>();
  for (const match of speciesSource.matchAll(/Species\(\s*id: "([^"]+)",\s*theme: \.(\w+),[\s\S]*?growthStages: (\w+)/g)) {
    const [, id, theme, ladder] = match as unknown as [string, string, string, string];
    const stages = ladders.get(ladder);
    if (stages === undefined || stages.length < 3) {
      throw new StudioError(`${shown(SPECIES)}: ${id}'s growth stages (${ladder}) didn't read as a ladder of three or more.`);
    }
    species.set(id, { id, theme, stages });
  }

  const journeySource = readFileSync(JOURNEYS, "utf8");
  const ids = new Map(
    [...journeySource.matchAll(/public static let (\w+)\s*=\s*"([^"]+)"/g)].map((match) => [match[1] as string, match[2] as string]),
  );
  const journeys = new Map<string, CatalogJourney>();
  for (const match of journeySource.matchAll(/Journey\(\s*id: JourneyID\.(\w+),\s*theme: \.(\w+)/g)) {
    const id = ids.get(match[1] as string);
    if (id !== undefined) journeys.set(id, { id, theme: match[2] as string });
  }
  const defaults = new Map<string, string>();
  for (const match of journeySource.matchAll(/case \.(\w+):\s*return JourneyID\.(\w+)/g)) {
    const id = ids.get(match[2] as string);
    if (id !== undefined) defaults.set(match[1] as string, id);
  }

  if (species.size < 10 || journeys.size < 10 || defaults.size === 0) {
    throw new StudioError(
      `Couldn't read the catalogs out of ${shown(SPECIES)} and ${shown(JOURNEYS)} ` +
        `(${species.size} species, ${journeys.size} journeys, ${defaults.size} defaults).`,
    );
  }
  for (const [theme, journey] of defaults) {
    if (journeys.get(journey)?.theme !== theme) throw new StudioError(`${shown(JOURNEYS)}: ${theme}'s default, ${journey}, isn't one of its journeys.`);
  }
  const ambientSource = readFileSync(AMBIENT, "utf8");
  const ambient = new Set([...ambientSource.matchAll(/^\s*case \w+ = "([^"]+)"\s*$/gm)].map((match) => match[1] as string));
  if (!ambient.has("still-water")) throw new StudioError(`Couldn't read AmbientScene's cases out of ${shown(AMBIENT)}.`);
  return { species, journeys, defaults, ambient };
}

/** The walking plan's arithmetic, as the app does it (`DailyWalkGoal`, `WalkPlanProjection`). */
export type PlanRules = {
  readonly stretchSteps: number;
  readonly minimumSteps: number;
  readonly targetSteps: number;
  readonly weeklyRise: number;
};

function constant(source: string, file: string, name: string): string {
  const value = new RegExp(`static let ${name}\\s*=\\s*([^\\n]+)`).exec(source)?.[1]?.trim();
  if (value === undefined) throw new StudioError(`${shown(file)} has no ${name}.`);
  return value;
}

const integer = (value: string, file: string, name: string) => {
  const number = Number(value.replaceAll("_", ""));
  if (!Number.isInteger(number)) throw new StudioError(`${shown(file)}: ${name} is ${value}, not a whole number of steps.`);
  return number;
};

export function readPlanRules(): PlanRules {
  const walk = readFileSync(DAILY_WALK, "utf8");
  const plan = readFileSync(PLAN, "utf8");
  const stretchSteps = integer(constant(walk, DAILY_WALK, "stretchSteps"), DAILY_WALK, "stretchSteps");
  const minimumSteps = integer(constant(walk, DAILY_WALK, "minimumSteps"), DAILY_WALK, "minimumSteps");
  const targetSteps = integer(constant(plan, PLAN, "targetSteps"), PLAN, "targetSteps");
  const rise = constant(plan, PLAN, "weeklyRise");
  const weeklyRise = rise === "DailyWalkGoal.stretchSteps" ? stretchSteps : integer(rise, PLAN, "weeklyRise");
  return { stretchSteps, minimumSteps, targetSteps, weeklyRise };
}

/**
 * The plan for a walker whose week averages `average` a day: the app's goal for them (the average
 * plus its stretch), the days until the plan reaches its target, rounded up as the app rounds
 * them, the weeks that is, and each week's goal from the first to the one that reaches the target.
 */
export function planFor(average: number, rules: PlanRules = readPlanRules()) {
  if (average % 100 !== 0) throw new StudioError(`The example walker's ${average} a day isn't a whole hundred, as the app's average is.`);
  const goal = Math.max(rules.minimumSteps, average + rules.stretchSteps);
  if (goal >= rules.targetSteps) throw new StudioError(`The example walker's goal, ${goal}, is already at the plan's target.`);
  const days = Math.floor(((rules.targetSteps - goal) * 7 + rules.weeklyRise - 1) / rules.weeklyRise);
  const weeks = Math.ceil(days / 7);
  const goals = Array.from({ length: weeks + 1 }, (_, week) => Math.min(rules.targetSteps, goal + rules.weeklyRise * week));
  return { goal, days, weeks, goals, target: rules.targetSteps, rise: rules.weeklyRise };
}
