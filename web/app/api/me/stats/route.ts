import { sql } from "drizzle-orm";
import { NextResponse } from "next/server";
import { user } from "@/db/auth-schema";
import { hexDetails, hexVisit, hexVisitDay } from "@/db/schema";
import { RequestTimer, requireSession, serverError } from "@/lib/api/route-helpers";
import { db } from "@/lib/db";

export const dynamic = "force-dynamic";

function streak(days: string[], now: Date): number {
  const dates = new Set(days);
  const cursor = new Date(Date.UTC(now.getUTCFullYear(), now.getUTCMonth(), now.getUTCDate()));
  const key = (date: Date) => date.toISOString().slice(0, 10);
  // A visit today or yesterday keeps the streak alive; older gaps end it.
  if (!dates.has(key(cursor))) cursor.setUTCDate(cursor.getUTCDate() - 1);
  let count = 0;
  while (dates.has(key(cursor))) {
    count += 1;
    cursor.setUTCDate(cursor.getUTCDate() - 1);
  }
  return count;
}

export async function GET(request: Request) {
  const timer = new RequestTimer();
  try {
    const session = await requireSession(request, timer);
    if (session instanceof NextResponse) return session;
    const userId = session.user.id;

    const [dayRows, [player], [regions], [game]] = await timer.time("db", () => Promise.all([
      db.execute<{ day: string }>(sql`
        select distinct ${hexVisitDay.day}::text as day from ${hexVisitDay}
        where ${hexVisitDay.userId} = ${userId}
        order by day desc
      `),
      db.execute<{ total_visits: string | null; troops: string | null; coins_earned: number | null; stipend_coins_earned: number; boxes_purchased: number | null }>(sql`
        select (select coalesce(sum(${hexVisit.total}), 0)::text from ${hexVisit}
          where ${hexVisit.userId} = ${userId}) as total_visits,
          (select coalesce(sum(${hexVisit.score}), 0)::text from ${hexVisit}
          where ${hexVisit.userId} = ${userId}) as troops,
          ${user.totalEarnings} as coins_earned, ${user.stipendCoinsEarned} as stipend_coins_earned,
          ${user.boxesPurchased} as boxes_purchased
        from ${user} where ${user.id} = ${userId}
      `),
      db.execute<{ suburbs: string; states: string; countries: string }>(sql`
        select count(distinct ${hexDetails.regionSuburb})::text as suburbs,
          count(distinct ${hexDetails.regionState})::text as states,
          count(distinct ${hexDetails.regionCountry})::text as countries
        from ${hexVisit}
        join ${hexDetails} on ${hexDetails.cell} = ${hexVisit.cell}
        where ${hexVisit.userId} = ${userId}
      `),
      db.execute<{ players: string; tiles: string; troops: string }>(sql`
        select (select count(*)::text from ${user}) as players,
          count(distinct ${hexVisit.cell})::text as tiles,
          coalesce(sum(${hexVisit.score}), 0)::text as troops
        from ${hexVisit}
      `),
    ]));

    const days = dayRows.map(({ day }) => day.slice(0, 10));
    const created = new Date(session.user.createdAt);
    const memberSince = Number.isNaN(+created) ? null : created.toISOString();
    return NextResponse.json({
      player: {
        daysPlayed: days.length,
        totalVisits: Number(player?.total_visits ?? 0),
        troops: Number(player?.troops ?? 0),
        coinsEarned: Math.max(Number(player?.coins_earned ?? 0), 0),
        stipendCoinsEarned: Math.max(Number(player?.stipend_coins_earned ?? 0), 0),
        boxesPurchased: Math.max(Number(player?.boxes_purchased ?? 0), 0),
        memberSince,
        currentStreak: streak(days, new Date()),
        regionsVisited: {
          suburb: Number(regions?.suburbs ?? 0),
          state: Number(regions?.states ?? 0),
          country: Number(regions?.countries ?? 0),
        },
      },
      game: {
        totalPlayers: Number(game?.players ?? 0),
        totalTilesVisited: Number(game?.tiles ?? 0),
        totalTroops: Number(game?.troops ?? 0),
      },
    }, { headers: { "Cache-Control": "private, no-store" } });
  } catch (error) {
    return serverError("Stats failed", error, "Unable to load stats");
  } finally {
    timer.log("GET /api/me/stats");
  }
}
