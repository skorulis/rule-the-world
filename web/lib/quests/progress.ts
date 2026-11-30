import { questActivity } from "@/db/schema";
import { db } from "@/lib/db";
import { utcDay } from "@/lib/powerups/daily-reward";

export type QuestTransaction = Parameters<Parameters<typeof db.transaction>[0]>[0];
export type QuestVisit = { cell: bigint; timestamp: Date };

export function dailyActivity(visits: QuestVisit[], newCells: Set<bigint>, now: Date) {
  const earliest = new Map<bigint, Date>();
  const today = new Set<bigint>();
  const day = utcDay(now);
  for (const { cell, timestamp } of visits) {
    if (!earliest.has(cell) || timestamp < earliest.get(cell)!) earliest.set(cell, timestamp);
    if (timestamp <= now && utcDay(timestamp) === day) today.add(cell);
  }
  return [...today].map((cell) => ({
    cell, day, isNew: newCells.has(cell) && utcDay(earliest.get(cell)!) === day,
  }));
}

export async function recordQuestActivity(
  tx: QuestTransaction, userId: string, visits: QuestVisit[], newCells: Set<bigint>, now: Date,
) {
  const rows = dailyActivity(visits, newCells, now);
  if (rows.length) await tx.insert(questActivity).values(rows.map((row) => ({ ...row, userId }))).onConflictDoNothing();
}
