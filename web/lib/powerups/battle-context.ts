import { sql } from "drizzle-orm";
import { gridDisk } from "h3-js";
import { hexVisit } from "@/db/schema";
import { db } from "@/lib/db";
import { battleFormulaVersion, type BattleInputs } from "./battle";

export function battleCells(cell: bigint): bigint[] {
  return gridDisk(cell.toString(16), 1).map((value) => BigInt(`0x${value}`));
}

export type BattleContext = BattleInputs & {
  cell: string;
  eligible: boolean;
  formulaVersion: number;
};

export async function loadBattleContext(
  userId: string, cell: bigint, executor: Pick<typeof db, "execute"> = db,
): Promise<{ context: BattleContext; defenderIds: string[] }> {
  const cells = battleCells(cell);
  const rows = await executor.execute<{
    cell: string; user_id: string; score: string; position: number;
  }>(sql`
    select ${hexVisit.cell}::text as cell, ${hexVisit.userId} as user_id, ${hexVisit.score} as score,
      rank() over (partition by ${hexVisit.cell} order by ${hexVisit.score} desc)::int as position
    from ${hexVisit}
    where ${hexVisit.cell} in (${sql.join(cells.map((value) => sql`${value.toString()}::bigint`), sql`, `)})
  `);
  const targetRows = rows.filter((row) => row.cell === cell.toString());
  const leaders = targetRows.filter((row) => row.position === 1 && Number(row.score) > 0);
  const defenderIds = leaders.filter((row) => row.user_id !== userId).map((row) => row.user_id);
  let attackerNeighbors = 0;
  let defenderNeighbors = 0;
  for (const neighbor of cells) {
    if (neighbor === cell) continue;
    const owners = rows.filter((row) => row.cell === neighbor.toString() && row.position === 1 && Number(row.score) > 0);
    if (owners.length !== 1) continue;
    if (owners[0].user_id === userId) attackerNeighbors++;
    else if (defenderIds.includes(owners[0].user_id)) defenderNeighbors++;
  }
  return {
    defenderIds,
    context: {
      cell: cell.toString(16), eligible: defenderIds.length > 0, formulaVersion: battleFormulaVersion,
      attackerScore: Number(targetRows.find((row) => row.user_id === userId)?.score ?? 0),
      defenderScore: Number(leaders[0]?.score ?? 0), attackerNeighbors, defenderNeighbors,
    },
  };
}
