import { readFileSync } from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { rarities, type Rarity } from "./rarity";

export interface LootBoxDefinition {
  id: number;
  name: string;
  cost: number;
  rarity: Rarity;
  rewardCount: number;
  odds: Partial<Record<Rarity, number>>;
}

function definitionsPath(): string {
  const candidates = [
    ...(import.meta.url ? [path.resolve(path.dirname(fileURLToPath(import.meta.url)), "../../data/lootboxes.json")] : []),
    path.resolve(process.cwd(), "data/lootboxes.json"),
    path.resolve(process.cwd(), "../data/lootboxes.json"),
  ];
  return candidates.find((candidate) => {
    try {
      readFileSync(candidate);
      return true;
    } catch {
      return false;
    }
  }) ?? candidates[0];
}

function isValidOdds(odds: unknown): odds is Partial<Record<Rarity, number>> {
  if (typeof odds !== "object" || odds === null || Array.isArray(odds)) return false;
  let sum = 0;
  for (const [key, value] of Object.entries(odds)) {
    if (!rarities.includes(key as Rarity)) return false;
    if (typeof value !== "number" || !Number.isFinite(value) || value <= 0 || value > 1) return false;
    sum += value;
  }
  return sum > 0 && Math.abs(sum - 1) < 1e-9;
}

export function parseLootBoxDefinitions(raw: unknown): LootBoxDefinition[] {
  if (!Array.isArray(raw)) throw new Error("lootboxes.json must be an array");
  const seen = new Set<number>();
  return raw.map((entry) => {
    const def = entry as Partial<LootBoxDefinition>;
    if (
      !Number.isSafeInteger(def.id) || (def.id as number) <= 0 ||
      typeof def.name !== "string" || def.name.trim() === "" ||
      !Number.isSafeInteger(def.cost) || (def.cost as number) <= 0 ||
      !rarities.includes(def.rarity as Rarity) ||
      !Number.isSafeInteger(def.rewardCount) || (def.rewardCount as number) <= 0 ||
      !isValidOdds(def.odds)
    ) {
      throw new Error(`Invalid loot box definition: ${JSON.stringify(entry)}`);
    }
    if (!seen.add(def.id as number)) {
      throw new Error(`Duplicate loot box id: ${def.id}`);
    }
    return def as LootBoxDefinition;
  });
}

export const lootBoxDefinitions: LootBoxDefinition[] = parseLootBoxDefinitions(
  JSON.parse(readFileSync(definitionsPath(), "utf8")),
);

const byId = new Map(lootBoxDefinitions.map((def) => [def.id, def]));

export function lootBoxDefinition(id: number): LootBoxDefinition | undefined {
  return byId.get(id);
}

/** Weighted rarity pick for a single reward roll, in catalog order. */
export function rollRarity(
  odds: Partial<Record<Rarity, number>>,
  random: () => number = Math.random,
): Rarity {
  const roll = random();
  let cumulative = 0;
  for (const rarity of rarities) {
    cumulative += odds[rarity] ?? 0;
    if (roll < cumulative) return rarity;
  }
  throw new Error(`Loot box odds do not cover roll ${roll}`);
}
