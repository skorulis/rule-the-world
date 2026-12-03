import { sql } from "drizzle-orm";
import type { db } from "@/lib/db";

export async function lockCells(executor: Pick<typeof db, "execute">, cells: bigint[]) {
  const sorted = [...new Set(cells)].sort((a, b) => a < b ? -1 : a > b ? 1 : 0);
  for (const cell of sorted) {
    await executor.execute(sql`select pg_advisory_xact_lock(${cell.toString()}::bigint)`);
  }
}
