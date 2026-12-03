import { randomInt } from "node:crypto";
import { and, eq, inArray, sql } from "drizzle-orm";
import { hexVisit } from "@/db/schema";
import type { db } from "@/lib/db";
import { recordQuestActivity } from "@/lib/quests/progress";
import { battleFormulaVersion, battleProbability, type BattleDiagnostics } from "./battle";
import { loadBattleContext } from "./battle-context";

type Transaction = Parameters<Parameters<typeof db.transaction>[0]>[0];

export async function resolveBattle(
  tx: Transaction, userId: string, cell: bigint, strength: number,
  client: BattleDiagnostics, roll: () => number = () => randomInt(10000),
) {
  const { context, defenderIds } = await loadBattleContext(userId, cell, tx);
  if (!context.eligible) return null;
  const probabilityBasisPoints = battleProbability(strength, context);
  const outcome = roll() < probabilityBasisPoints ? "success" : "failure";
  if (outcome === "success") {
    const existing = await tx.select({ cell: hexVisit.cell }).from(hexVisit)
      .where(and(eq(hexVisit.userId, userId), eq(hexVisit.cell, cell)));
    const scores = await tx.execute<{ attacker_score: string }>(sql`
      select greatest(1::numeric,
        coalesce(max(${hexVisit.score}) filter (where ${hexVisit.userId} = ${userId}), 0),
        coalesce(max(${hexVisit.score}) filter (
          where ${hexVisit.userId} <> ${userId}
          and ${hexVisit.userId} not in (${sql.join(defenderIds.map((id) => sql`${id}`), sql`, `)})
        ) + 1, 1)
      )::text as attacker_score
      from ${hexVisit} where ${hexVisit.cell} = ${cell.toString()}::bigint
    `);
    const attackerScore = scores[0].attacker_score;
    await tx.insert(hexVisit).values({ userId, cell, lastVisit: new Date(0), score: attackerScore })
      .onConflictDoUpdate({ target: [hexVisit.userId, hexVisit.cell], set: { score: attackerScore } });
    await tx.update(hexVisit).set({
      score: sql`${attackerScore}::numeric - 1`,
      battlePenalty: sql`${hexVisit.battlePenalty} + ${hexVisit.score} - (${attackerScore}::numeric - 1)`,
    }).where(and(eq(hexVisit.cell, cell), inArray(hexVisit.userId, defenderIds)));
    const now = new Date();
    await recordQuestActivity(tx, userId, [{ cell, timestamp: now }], new Set(existing.length ? [] : [cell]), now);
  }
  const result = { outcome, cell: cell.toString(16), probabilityBasisPoints, formulaVersion: battleFormulaVersion };
  console.info("Battle resolved", {
    ...result, clientProbabilityBasisPoints: client.probabilityBasisPoints,
    clientFormulaVersion: client.formulaVersion,
    deltaBasisPoints: probabilityBasisPoints - client.probabilityBasisPoints,
    attackerScore: context.attackerScore, defenderScore: context.defenderScore,
    attackerNeighbors: context.attackerNeighbors, defenderNeighbors: context.defenderNeighbors,
  });
  return result;
}
