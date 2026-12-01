import { sql } from "drizzle-orm";
import { deviceToken, userSnapshot } from "@/db/schema";
import { db } from "@/lib/db";
import { createPushSender, type PushEnvironment, type PushSender } from "@/lib/notifications/apns";
import { regionAggregates } from "@/lib/rankings/aggregates";

export interface SnapshotsSummary {
  day: string;
  users: number;
  snapshots: number;
  notifications: number;
  sent: number;
  failed: number;
  skipped: number;
  durationMs: number;
}

const tiles = (count: number) => (count === 1 ? "tile" : "tiles");

/**
 * Builds the recap body from day-over-day deltas. Returns null when nothing
 * changed so callers skip the notification entirely. `ownedDelta` may be
 * negative when the player lost tiles to rivals.
 */
export function buildRecapMessage(visitedDelta: number, ownedDelta: number): string | null {
  const parts: string[] = [];
  if (visitedDelta > 0) {
    parts.push(`visited ${visitedDelta} new ${tiles(visitedDelta)}`);
  }
  if (ownedDelta > 0) {
    parts.push(`gained ownership of ${ownedDelta} ${tiles(ownedDelta)}`);
  } else if (ownedDelta < 0) {
    parts.push(`lost ownership of ${-ownedDelta} ${tiles(-ownedDelta)}`);
  }
  return parts.length ? `Yesterday you ${parts.join(" and ")}.` : null;
}

/** `YYYY-MM-DD` for `date` in UTC; `offsetDays` shifts the day boundary. */
function utcDay(date: Date, offsetDays = 0): string {
  const shifted = new Date(date.getTime() + offsetDays * 24 * 60 * 60 * 1000);
  return shifted.toISOString().slice(0, 10);
}

/**
 * Snapshots every player's global visited/owned totals for the UTC day
 * containing `now`, then pushes a recap of the day-over-day delta to their
 * enabled device tokens. Users without a previous snapshot establish a
 * baseline silently; existing rows for the day are left untouched so reruns
 * don't double-insert, and `notified_at` prevents duplicate recaps.
 */
export async function snapshotDay(
  now: Date = new Date(),
  sender: PushSender = createPushSender(),
): Promise<SnapshotsSummary> {
  const started = Date.now();
  const day = utcDay(now);
  const previousDay = utcDay(now, -1);

  const pending = await db.transaction(async (tx) => {
    await tx.execute(sql`select pg_advisory_xact_lock(hashtext('user_snapshots'))`);

    const totals = await tx.execute<{ user_id: string; visited: number; owned: number }>(sql`
      select user_id, visited, owned from (${regionAggregates()}) as totals
      where type = 'global'
    `);
    const previousRows = await tx.execute<{ user_id: string; visited_count: number; owned_count: number }>(sql`
      select ${userSnapshot.userId} as user_id, ${userSnapshot.visitedCount} as visited_count,
        ${userSnapshot.ownedCount} as owned_count
      from ${userSnapshot} where ${userSnapshot.day} = ${previousDay}
    `);
    const existingRows = await tx.execute<{ user_id: string; notified_at: Date | null }>(sql`
      select ${userSnapshot.userId} as user_id, ${userSnapshot.notifiedAt} as notified_at
      from ${userSnapshot} where ${userSnapshot.day} = ${day}
    `);

    const previous = new Map(previousRows.map((row) => [row.user_id, row]));
    const existing = new Map(existingRows.map((row) => [row.user_id, row.notified_at]));

    const inserts: { userId: string; day: string; visitedCount: number; ownedCount: number }[] = [];
    const notifications: { userId: string; message: string }[] = [];
    for (const total of totals) {
      const visited = Number(total.visited);
      const owned = Number(total.owned);
      if (!existing.has(total.user_id)) {
        inserts.push({ userId: total.user_id, day, visitedCount: visited, ownedCount: owned });
      }
      if (existing.get(total.user_id)) continue;
      const prior = previous.get(total.user_id);
      if (!prior) continue;
      const message = buildRecapMessage(visited - Number(prior.visited_count), owned - Number(prior.owned_count));
      if (message) notifications.push({ userId: total.user_id, message });
    }

    if (inserts.length) {
      await tx.insert(userSnapshot).values(inserts).onConflictDoNothing();
    }
    return { users: totals.length, snapshots: inserts.length, notifications };
  });

  let sent = 0;
  let failed = 0;
  let skipped = 0;
  try {
    for (const { userId, message } of pending.notifications) {
      const devices = await db
        .select({ token: deviceToken.token, environment: deviceToken.environment })
        .from(deviceToken)
        .where(sql`${deviceToken.userId} = ${userId} and ${deviceToken.enabled}`);
      let notified = false;
      for (const device of devices) {
        const { result } = await sender.send(
          { token: device.token, environment: device.environment as PushEnvironment },
          message,
        );
        if (result === "sent") sent += 1;
        else if (result === "skipped") skipped += 1;
        else failed += 1;
        notified ||= result !== "failed";
      }
      if (notified) {
        await db
          .update(userSnapshot)
          .set({ notifiedAt: now })
          .where(sql`${userSnapshot.userId} = ${userId} and ${userSnapshot.day} = ${day}`);
      }
    }
  } finally {
    await sender.close();
  }

  return {
    day,
    users: pending.users,
    snapshots: pending.snapshots,
    notifications: pending.notifications.length,
    sent,
    failed,
    skipped,
    durationMs: Date.now() - started,
  };
}
