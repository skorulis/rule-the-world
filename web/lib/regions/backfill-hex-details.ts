import { sql } from "drizzle-orm";
import { hexDetails, hexVisit } from "@/db/schema";
import { db } from "@/lib/db";
import { calculateHexDetails } from "./hex-details";
import { classificationGuard } from "./repair-hex-details";

export interface HexDetailsBackfillSummary {
  scanned: number;
  inserted: number;
  updated: number;
  durationMs: number;
}

type VisitedRow = {
  cell: string;
  details_cell: string | null;
  region_country: string | null;
  region_state: string | null;
  region_suburb: string | null;
};

/**
 * Reclassifies every cell present in `hex_visit` so region aggregates stop
 * undercounting visits recorded before classification existed or geometry changed.
 * Inserts missing `hex_details` rows and updates stale region fields in place.
 */
export async function backfillHexDetails(
  { batchSize = 500 }: { batchSize?: number } = {},
): Promise<HexDetailsBackfillSummary> {
  if (!Number.isSafeInteger(batchSize) || batchSize < 1 || batchSize > 5000) {
    throw new Error("Invalid backfill batch size");
  }
  const started = Date.now();
  const summary = { scanned: 0, inserted: 0, updated: 0, durationMs: 0 };
  let after: bigint | undefined;
  while (true) {
    const rows = await db.execute<VisitedRow>(sql`
      select visited.cell::text as cell, ${hexDetails.cell}::text as details_cell,
        ${hexDetails.regionCountry}::text as region_country,
        ${hexDetails.regionState}::text as region_state,
        ${hexDetails.regionSuburb}::text as region_suburb
      from (select distinct ${hexVisit.cell} as cell from ${hexVisit}) as visited
      left join ${hexDetails} on ${hexDetails.cell} = visited.cell
      ${after === undefined ? sql`` : sql`where visited.cell > ${after}`}
      order by visited.cell
      limit ${batchSize}
    `);
    if (!rows.length) break;

    const inserts: (typeof hexDetails.$inferInsert)[] = [];
    const changes: { before: typeof hexDetails.$inferSelect; after: typeof hexDetails.$inferSelect }[] = [];
    for (const row of rows) {
      const cell = BigInt(row.cell);
      const calculated = calculateHexDetails(cell);
      if (row.details_cell === null) {
        inserts.push(calculated);
        continue;
      }
      const before = {
        cell,
        regionCountry: row.region_country === null ? null : BigInt(row.region_country),
        regionState: row.region_state === null ? null : BigInt(row.region_state),
        regionSuburb: row.region_suburb === null ? null : BigInt(row.region_suburb),
      };
      if (before.regionCountry !== calculated.regionCountry
        || before.regionState !== calculated.regionState
        || before.regionSuburb !== calculated.regionSuburb) {
        changes.push({ before, after: calculated });
      }
    }

    await db.transaction(async (tx) => {
      if (inserts.length) {
        await tx.insert(hexDetails).values(inserts).onConflictDoNothing();
      }
      for (const { before, after } of changes) {
        await tx.update(hexDetails).set({
          regionCountry: after.regionCountry,
          regionState: after.regionState,
          regionSuburb: after.regionSuburb,
        }).where(classificationGuard(before));
      }
    });

    summary.scanned += rows.length;
    summary.inserted += inserts.length;
    summary.updated += changes.length;
    after = BigInt(rows[rows.length - 1].cell);
    if (rows.length < batchSize) break;
  }
  summary.durationMs = Date.now() - started;
  return summary;
}
