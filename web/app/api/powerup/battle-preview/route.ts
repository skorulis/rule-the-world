import { NextResponse } from "next/server";
import { jsonError, RequestTimer, requireSession, serverError } from "@/lib/api/route-helpers";
import { loadBattleContext } from "@/lib/powerups/battle-context";
import { isVisitCell } from "@/lib/visits/visit-batch";

export const dynamic = "force-dynamic";

export async function GET(request: Request) {
  const timer = new RequestTimer();
  try {
    const session = await requireSession(request, timer);
    if (session instanceof NextResponse) return session;
    const cell = new URL(request.url).searchParams.get("cell");
    if (!cell || !isVisitCell(cell)) return jsonError("Invalid tile", 400);
    const { context } = await timer.time("preview", () => loadBattleContext(session.user.id, BigInt(`0x${cell}`)));
    return NextResponse.json(context, { headers: { "Cache-Control": "private, no-store" } });
  } catch (error) {
    return serverError("Battle preview failed", error, "Unable to preview battle");
  } finally {
    timer.log("GET /api/powerup/battle-preview");
  }
}
