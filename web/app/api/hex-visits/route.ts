import { eq, sql, sum } from "drizzle-orm";
import { alias } from "drizzle-orm/pg-core";
import { NextResponse } from "next/server";
import { hexVisit } from "@/db/schema";
import { RequestTimer, requireSession, serverError } from "@/lib/api/route-helpers";
import { db } from "@/lib/db";

export async function GET(request: Request) {
  const timer = new RequestTimer();
  try {
    const session = await requireSession(request, timer);
    if (session instanceof NextResponse) return session;
    const cellVisit = alias(hexVisit, "cell_visit");
    const rows = await timer.time("db", () => db.select({
      cell: hexVisit.cell,
      total: hexVisit.total,
      lastVisit: hexVisit.lastVisit,
      score: hexVisit.score,
      lastScore: hexVisit.lastScore,
      battlePenalty: hexVisit.battlePenalty,
      totalVisits: sum(cellVisit.total),
      rivalScore: sql<string | null>`max(${cellVisit.score}) filter (where ${cellVisit.userId} <> ${session.user.id})`,
    }).from(hexVisit)
      .innerJoin(cellVisit, eq(cellVisit.cell, hexVisit.cell))
      .where(eq(hexVisit.userId, session.user.id))
      .groupBy(hexVisit.userId, hexVisit.cell, hexVisit.total, hexVisit.lastVisit, hexVisit.score, hexVisit.lastScore)
      .orderBy(hexVisit.cell));
    return NextResponse.json({
      visits: rows.map((visit) => ({
        totals: {
          totalVisits: Number(visit.totalVisits ?? 0),
          rivalScore: Number(visit.rivalScore ?? 0),
        },
        userVisit: {
          cell: visit.cell.toString(16),
          total: visit.total,
          lastVisit: visit.lastVisit.toISOString(),
          score: Number(visit.score),
          lastScore: Number(visit.lastScore),
          battlePenalty: Number(visit.battlePenalty ?? 0),
        },
      })),
    }, { headers: { "Cache-Control": "private, no-store" } });
  } catch {
    return serverError("Visit download failed", undefined, "Unable to download visits");
  } finally {
    timer.log("GET /api/hex-visits");
  }
}
