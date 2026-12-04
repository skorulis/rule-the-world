import { NextResponse } from "next/server";
import { jsonError, RequestTimer, requireSession, serverError } from "@/lib/api/route-helpers";
import { getTutorialQuests, TutorialQuestError } from "@/lib/quests/tutorial-quests";

export const dynamic = "force-dynamic";

export async function GET(request: Request) {
  const timer = new RequestTimer();
  try {
    const session = await requireSession(request, timer);
    if (session instanceof NextResponse) return session;
    return NextResponse.json(await getTutorialQuests(session.user.id),
      { headers: { "Cache-Control": "private, no-store" } });
  } catch (error) {
    if (error instanceof TutorialQuestError) return jsonError(error.message, error.status);
    return serverError("Tutorial quests failed", error, "Unable to load tutorial quests");
  } finally {
    timer.log("GET /api/tutorial-quests");
  }
}
