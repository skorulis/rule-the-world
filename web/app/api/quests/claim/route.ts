import { NextResponse } from "next/server";
import { jsonError, readJsonBody, RequestTimer, requireSession, serverError } from "@/lib/api/route-helpers";
import { claimQuest, QuestError } from "@/lib/quests/daily-quests";

export const dynamic = "force-dynamic";

export async function POST(request: Request) {
  const timer = new RequestTimer();
  try {
    const session = await requireSession(request, timer);
    if (session instanceof NextResponse) return session;
    const body = await readJsonBody(request);
    if (body instanceof NextResponse) return body;
    if (typeof body.day !== "string" || !/^\d{4}-\d{2}-\d{2}$/.test(body.day)
      || typeof body.questId !== "string" || body.questId.length > 32) return jsonError("Invalid daily quest", 400);
    return NextResponse.json(await claimQuest(session.user.id, body.day, body.questId),
      { headers: { "Cache-Control": "private, no-store" } });
  } catch (error) {
    if (error instanceof QuestError) return jsonError(error.message, error.status);
    return serverError("Quest claim failed", error, "Unable to claim quest reward");
  } finally {
    timer.log("POST /api/quests/claim");
  }
}
