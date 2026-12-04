import { sql } from "drizzle-orm";
import { NextResponse } from "next/server";
import { user } from "@/db/auth-schema";
import { hexVisit } from "@/db/schema";
import { RequestTimer, requireSession, serverError } from "@/lib/api/route-helpers";
import { db } from "@/lib/db";

export const dynamic = "force-dynamic";

type Entry = { userId: string; name: string; rank: number; value: number };
type Board = { leaders: Entry[]; currentPlayer: Entry | null };
type Row = {
  metric: "troops" | "coinsEarned";
  user_id: string;
  name: string;
  rank: string;
  position: string;
  value: string;
};

export async function GET(request: Request) {
  const timer = new RequestTimer();
  try {
    const session = await requireSession(request, timer);
    if (session instanceof NextResponse) return session;

    const rows = await timer.time("db", () => db.execute<Row>(sql`
      with troop_totals as (
        select ${hexVisit.userId} as user_id, sum(${hexVisit.score}) as troops
        from ${hexVisit} group by ${hexVisit.userId}
      ), totals as (
        select ${user.id} as user_id, ${user.name} as name,
          coalesce(troop_totals.troops, 0) as troops,
          greatest(${user.totalEarnings}, 0) as coins_earned
        from ${user} left join troop_totals on troop_totals.user_id = ${user.id}
      ), metrics as (
        select user_id, name, 'troops' as metric, troops as value from totals
        union all
        select user_id, name, 'coinsEarned' as metric, coins_earned as value from totals
      ), ranked as (
        select *, rank() over (partition by metric order by value desc) as rank,
          row_number() over (partition by metric order by value desc, user_id) as position
        from metrics
      )
      select metric, user_id, name, rank::text, position::text, value::text
      from ranked where position <= 50 or user_id = ${session.user.id}
      order by metric, position
    `));

    const boards: Record<Row["metric"], Board> = {
      troops: { leaders: [], currentPlayer: null },
      coinsEarned: { leaders: [], currentPlayer: null },
    };
    for (const row of rows) {
      const entry: Entry = {
        userId: row.user_id, name: row.name, rank: Number(row.rank), value: Number(row.value),
      };
      if (!Number.isSafeInteger(entry.rank) || entry.rank < 1 ||
          !Number.isFinite(entry.value) || entry.value < 0) {
        throw new Error("Invalid leaderboard total");
      }
      if (Number(row.position) <= 50) boards[row.metric].leaders.push(entry);
      if (row.user_id === session.user.id) boards[row.metric].currentPlayer = entry;
    }
    return NextResponse.json(boards, { headers: { "Cache-Control": "private, no-store" } });
  } catch (error) {
    return serverError("Leaderboards failed", error, "Unable to load leaderboards");
  } finally {
    timer.log("GET /api/leaderboards");
  }
}
