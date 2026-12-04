import { sql } from "drizzle-orm";
import { NextResponse } from "next/server";
import { type RegionRanking, user } from "@/db/auth-schema";
import { jsonError, RequestTimer, requireSession, serverError } from "@/lib/api/route-helpers";
import { db } from "@/lib/db";
import { recordPlayerEvents, stipendMessage } from "@/lib/events/player-events";
import { utcDay } from "@/lib/powerups/daily-reward";
import { dailyStipend } from "@/lib/stipend";
import { rankingsForUser } from "@/lib/rankings/query";
import { featureAccess } from "@/lib/quests/tutorial-access";

export const dynamic = "force-dynamic";

export async function POST(request: Request) {
  const timer = new RequestTimer();
  try {
    const session = await requireSession(request, timer);
    if (session instanceof NextResponse) return session;

    const rows = await timer.time("stipendRead", () => db.execute<{
      rankings: RegionRanking[] | null;
      stipend_day: string | null;
      daily_rewards_unlocked: boolean;
    }>(sql`
      select ${rankingsForUser()} as rankings, ${user.stipendDay}::text as stipend_day,
        ${featureAccess(session.user.id, "daily_rewards")} as daily_rewards_unlocked
      from ${user} where ${user.id} = ${session.user.id}
    `));
    if (!rows[0]?.daily_rewards_unlocked) return jsonError("Unlock Daily Rewards through the tutorial first", 403);
    const today = utcDay(new Date());
    if (rows[0]?.stipend_day === today) return jsonError("Stipend already collected", 409);

    const stipend = dailyStipend(rows[0]?.rankings ?? []);
    const updated = await timer.time("stipendWrite", () => db.execute<{ coins: number }>(sql`
      update ${user}
      set "coins" = coalesce(${user.coins}, 0) + ${stipend},
        "total_earnings" = coalesce(${user.totalEarnings}, 0) + ${stipend},
        "stipend_coins_earned" = ${user.stipendCoinsEarned} + ${stipend},
        "stipend_day" = ${today}::date
      where ${user.id} = ${session.user.id}
        and ${featureAccess(session.user.id, "daily_rewards")}
        and (${user.stipendDay} is null or ${user.stipendDay} < ${today}::date)
      returning ${user.coins} as coins
    `));
    if (!updated[0]) return jsonError("Stipend already collected", 409);
    await recordPlayerEvents(db, [{ userId: session.user.id, message: stipendMessage(stipend) }]);
    return NextResponse.json({ stipend, coins: updated[0].coins }, { headers: { "Cache-Control": "private, no-store" } });
  } catch (error) {
    return serverError("Stipend collection failed", error, "Unable to collect stipend");
  } finally {
    timer.log("POST /api/stipend");
  }
}
