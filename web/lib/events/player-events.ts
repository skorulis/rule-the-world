import { sql, type SQLWrapper } from "drizzle-orm";
import { playerEvent } from "@/db/schema";

/** Satisfied by both `db` and a transaction handle. */
type Executor = { execute: (query: SQLWrapper) => Promise<unknown> };

export type RankChangeDirection = "gained" | "lost";

export interface RankChangeEvent {
  userId: string;
  direction: RankChangeDirection;
  rank: number;
  regionType: "global" | "country" | "state" | "suburb";
  region: number;
}

/** Serializes a rank-change event into the structured message stored in `player_event.message`. */
export function rankChangeMessage(event: Omit<RankChangeEvent, "userId">): string {
  return JSON.stringify({
    type: "rank_change",
    direction: event.direction,
    rank: event.rank,
    regionType: event.regionType,
    region: event.region,
  });
}

export type AuthAction = "sign_up" | "sign_in";

export function authMessage(action: AuthAction): string {
  return JSON.stringify({ type: "auth", action });
}

export function stipendMessage(amount: number): string {
  return JSON.stringify({ type: "stipend", amount });
}

export async function recordPlayerEvents(
  executor: Executor,
  events: { userId: string; message: string }[],
): Promise<void> {
  if (!events.length) return;
  const rows = events.map((event) => ({ user_id: event.userId, message: event.message }));
  await executor.execute(sql`
    insert into ${playerEvent} (user_id, message)
    select user_id, message
    from jsonb_to_recordset(${JSON.stringify(rows)}::jsonb) as payload(
      user_id text, message text
    )
  `);
}

export async function recordRankChanges(executor: Executor, events: RankChangeEvent[]): Promise<void> {
  await recordPlayerEvents(executor, events.map((event) => ({
    userId: event.userId,
    message: rankChangeMessage(event),
  })));
}

/** Events are retained for 7 days; the daily rankings cron calls this to prune. */
export async function prunePlayerEvents(executor: Executor): Promise<void> {
  await executor.execute(sql`
    delete from ${playerEvent}
    where ${playerEvent.createdAt} < now() - interval '7 days'
  `);
}
