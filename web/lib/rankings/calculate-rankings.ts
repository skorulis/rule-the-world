import { sql } from "drizzle-orm";
import { playerRanking } from "@/db/schema";
import { prunePlayerEvents, recordRankChanges, type RankChangeEvent } from "../events/player-events";
import { db } from "@/lib/db";
import { loadRegionAggregates } from "./aggregates";
import { allocateRanks, type RegionPlayer } from "./allocate";
import { countryRanks, globalRanks, stateRanks, suburbRanks } from "./ranks";

export interface RankingsSummary {
  regions: number;
  players: number;
  assignments: number;
  durationMs: number;
}

/** Recalculates every player's country rank and replaces `user.rankings` in one transaction. */
export async function calculateRankings(): Promise<RankingsSummary> {
  const started = Date.now();
  return db.transaction(async (tx) => {
    await tx.execute(sql`select pg_advisory_xact_lock(hashtext('calculate_rankings'))`);

    const rows = await loadRegionAggregates(tx);

    const regions = new Map<string, { id: number; type: "global" | "country" | "state" | "suburb"; players: RegionPlayer[] }>();
    for (const row of rows) {
      const id = Number(row.region);
      if (!Number.isSafeInteger(id) || id <= 0) continue;
      const key = `${row.type}:${id}`;
      const region = regions.get(key) ?? { id, type: row.type, players: [] };
      region.players.push({ userId: row.user_id, owned: Number(row.owned), visited: Number(row.visited), score: Number(row.score) });
      regions.set(key, region);
    }

    const rankings: {
      user_id: string;
      region_id: number;
      region_type: "global" | "country" | "state" | "suburb";
      visit_count: number;
      owned_count: number;
      rank_number: number;
    }[] = [];
    let assignments = 0;
    const priority = { global: 0, country: 1, state: 2, suburb: 3 };
    const definitions = { global: globalRanks, country: countryRanks, state: stateRanks, suburb: suburbRanks };
    const ordered = [...regions.values()].sort((a, b) =>
      priority[a.type] - priority[b.type] || a.id - b.id);
    for (const { id, type, players } of ordered) {
      const byId = new Map(players.map((player) => [player.userId, player]));
      for (const [userId, number] of allocateRanks(players, definitions[type])) {
        const player = byId.get(userId);
        rankings.push({ user_id: userId, region_id: id, region_type: type,
          rank_number: number, visit_count: player?.visited ?? 0, owned_count: player?.owned ?? 0 });
        assignments += 1;
      }
    }

    const existing = await tx.execute<{
      user_id: string;
      region_id: string;
      region_type: "global" | "country" | "state" | "suburb";
      rank_number: number;
    }>(sql`
      select ${playerRanking.userId} as user_id, ${playerRanking.regionId} as region_id,
        ${playerRanking.regionType} as region_type, ${playerRanking.rankNumber} as rank_number
      from ${playerRanking}
    `);
    const previous = new Map(
      existing.map((row) => [`${row.user_id}:${row.region_type}:${row.region_id}`, row.rank_number]),
    );

    const events: RankChangeEvent[] = [];
    const assigned = new Set<string>();
    for (const row of rankings) {
      const key = `${row.user_id}:${row.region_type}:${row.region_id}`;
      assigned.add(key);
      const prior = previous.get(key);
      if (prior === undefined || row.rank_number < prior) {
        events.push({ userId: row.user_id, direction: "gained", rank: row.rank_number,
          regionType: row.region_type, region: row.region_id });
      } else if (row.rank_number > prior) {
        events.push({ userId: row.user_id, direction: "lost", rank: row.rank_number,
          regionType: row.region_type, region: row.region_id });
      }
    }
    for (const [key, rank] of previous) {
      if (assigned.has(key)) continue;
      const [userId, regionType, regionId] = key.split(":");
      events.push({ userId, direction: "lost", rank,
        regionType: regionType as RankChangeEvent["regionType"], region: Number(regionId) });
    }

    await tx.execute(sql`delete from ${playerRanking}`);
    if (rankings.length) {
      await tx.execute(sql`
        insert into ${playerRanking} (user_id, region_id, region_type, visit_count, owned_count, rank_number)
        select user_id, region_id, region_type, visit_count, owned_count, rank_number
        from jsonb_to_recordset(${JSON.stringify(rankings)}::jsonb) as payload(
          user_id text, region_id bigint, region_type text, visit_count integer, owned_count integer, rank_number integer
        )
      `);
    }

    await recordRankChanges(tx, events);
    await prunePlayerEvents(tx);

    return {
      regions: regions.size,
      players: new Set(rows.map((row) => row.user_id)).size,
      assignments,
      durationMs: Date.now() - started,
    };
  });
}
