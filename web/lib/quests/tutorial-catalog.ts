import { readFileSync } from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

export type TutorialDefinition = {
  id: number;
  message: string;
  icon: string;
  goal: { type: "visit_tiles" | "claim_stipend" | "purchase_box"; target: number };
  reward: { type: "coins" | "unlock_daily_rewards" | "unlock_maneuvers"; amount: number };
};

export function parseTutorialQuests(raw: unknown): TutorialDefinition[] {
  if (!Array.isArray(raw)) throw new Error("Tutorial quests must be an array");
  const seen = new Set<number>();
  const positive = (n: unknown): n is number => Number.isSafeInteger(n) && Number(n) > 0 && Number(n) <= 2_147_483_647;
  return raw.map((entry) => {
    const quest = entry as TutorialDefinition | null;
    if (!quest || !positive(quest.id) || seen.has(quest.id)
      || typeof quest.message !== "string" || !quest.message.trim()
      || typeof quest.icon !== "string" || !quest.icon.trim()
      || !["visit_tiles", "claim_stipend", "purchase_box"].includes(quest.goal?.type) || !positive(quest.goal?.target)
      || (quest.goal.type === "claim_stipend" && quest.goal.target !== 1)
      || !(quest.reward?.type === "coins" ? positive(quest.reward.amount)
        : typeof quest.reward?.type === "string" && quest.reward.type.startsWith("unlock_") && quest.reward.amount === 0)) {
      throw new Error("Invalid or duplicate tutorial quest");
    }
    seen.add(quest.id);
    return { id: quest.id, message: quest.message, icon: quest.icon, goal: quest.goal, reward: quest.reward };
  }).sort((a, b) => a.id - b.id);
}

const candidates = [
  ...(import.meta.url ? [path.resolve(path.dirname(fileURLToPath(import.meta.url)), "../../../data/tutorial-quests.json")] : []),
  path.resolve(process.cwd(), "data/tutorial-quests.json"),
  path.resolve(process.cwd(), "../data/tutorial-quests.json"),
];
const file = candidates.find((candidate) => {
  try { readFileSync(candidate); return true; } catch { return false; }
}) ?? candidates[0];
export const tutorialDefinitions = parseTutorialQuests(JSON.parse(readFileSync(file, "utf8")));
