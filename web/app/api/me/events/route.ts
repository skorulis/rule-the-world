import { sql } from "drizzle-orm";
import { NextResponse } from "next/server";
import { playerEvent } from "@/db/schema";
import { RequestTimer, requireSession, serverError } from "@/lib/api/route-helpers";
import { db } from "@/lib/db";

export const dynamic = "force-dynamic";

const eventLimit = 200;

export async function GET(request: Request) {
  const timer = new RequestTimer();
  try {
    const session = await requireSession(request, timer);
    if (session instanceof NextResponse) return session;

    const rows = await timer.time("events", () => db.execute<{
      id: string;
      at: Date;
      message: string;
    }>(sql`
      select ${playerEvent.id} as id, ${playerEvent.createdAt} as at, ${playerEvent.message} as message
      from ${playerEvent}
      where ${playerEvent.userId} = ${session.user.id}
        and ${playerEvent.createdAt} > now() - interval '7 days'
      order by ${playerEvent.createdAt} desc
      limit ${eventLimit}
    `));

    return NextResponse.json({
      events: rows.map((row) => ({
        id: Number(row.id),
        at: new Date(row.at).toISOString(),
        message: row.message,
      })),
    }, { headers: { "Cache-Control": "private, no-store" } });
  } catch (error) {
    return serverError("Event log failed", error, "Unable to load activity");
  } finally {
    timer.log("GET /api/me/events");
  }
}
