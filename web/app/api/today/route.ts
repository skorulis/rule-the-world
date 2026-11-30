import { NextResponse } from "next/server";
import { jsonError, RequestTimer, requireSession, serverError } from "@/lib/api/route-helpers";
import { getToday, QuestError } from "@/lib/quests/daily-quests";

export const dynamic = "force-dynamic";

export async function GET(request: Request) {
  const timer = new RequestTimer();
  try {
    const session = await requireSession(request, timer);
    if (session instanceof NextResponse) return session;
    return NextResponse.json(await getToday(session.user.id), { headers: { "Cache-Control": "private, no-store" } });
  } catch (error) {
    if (error instanceof QuestError) return jsonError(error.message, error.status);
    return serverError("Today failed", error, "Unable to load daily quests");
  } finally {
    timer.log("GET /api/today");
  }
}
