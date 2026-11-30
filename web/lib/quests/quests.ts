import { readFileSync } from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

export const questRarities = ["common", "rare", "epic"] as const;
export type QuestRarity = typeof questRarities[number];
export type QuestType = "visit_tiles" | "visit_new_tiles";
export type QuestDefinition = { id: number; type: QuestType; rarity: QuestRarity; value: number; coinReward: number };

export function parseQuests(raw: unknown): QuestDefinition[] {
  if (!Array.isArray(raw)) throw new Error("quests.json must be an array");
  const seen = new Set<number>();
  const result = raw.map((entry) => {
    if (!entry || typeof entry !== "object") throw new Error("Invalid quest");
    const def = entry as QuestDefinition;
    if (![def.id, def.value, def.coinReward].every((n) => Number.isSafeInteger(n) && n > 0 && n <= 2_147_483_647)
      || !questRarities.includes(def.rarity) || !["visit_tiles", "visit_new_tiles"].includes(def.type)
      || seen.has(def.id)) throw new Error("Invalid or duplicate quest definition");
    seen.add(def.id);
    return def;
  });
  if (questRarities.some((rarity) => !result.some((def) => def.rarity === rarity))) {
    throw new Error("Every daily quest rarity needs a definition");
  }
  return result;
}

const candidates = [
  ...(import.meta.url ? [path.resolve(path.dirname(fileURLToPath(import.meta.url)), "../../../data/quests.json")] : []),
  path.resolve(process.cwd(), "data/quests.json"),
  path.resolve(process.cwd(), "../data/quests.json"),
];
const file = candidates.find((candidate) => {
  try { readFileSync(candidate); return true; } catch { return false; }
}) ?? candidates[0];
export const questDefinitions = parseQuests(JSON.parse(readFileSync(file, "utf8")));

export function selectQuests(random: () => number = Math.random): QuestDefinition[] {
  return questRarities.map((rarity) => {
    const pool = questDefinitions.filter((def) => def.rarity === rarity);
    return pool[Math.floor(random() * pool.length)];
  });
}
