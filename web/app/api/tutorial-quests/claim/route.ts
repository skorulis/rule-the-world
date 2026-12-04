import { NextResponse } from "next/server";
import { jsonError, readJsonBody, RequestTimer, requireSession, serverError } from "@/lib/api/route-helpers";
import { claimTutorialQuest, TutorialQuestError } from "@/lib/quests/tutorial-quests";

export const dynamic = "force-dynamic";

export async function POST(request: Request) {
  const timer = new RequestTimer();
  try {
    const session = await requireSession(request, timer);
    if (session instanceof NextResponse) return session;
    const body = await readJsonBody(request);
    if (body instanceof NextResponse) return body;
    if (!Number.isSafeInteger(body.questId) || Number(body.questId) <= 0 || Number(body.questId) > 2_147_483_647) {
      return jsonError("Invalid tutorial quest", 400);
    }
    return NextResponse.json(await claimTutorialQuest(session.user.id, body.questId as number),
      { headers: { "Cache-Control": "private, no-store" } });
  } catch (error) {
    if (error instanceof TutorialQuestError) return jsonError(error.message, error.status);
    return serverError("Tutorial claim failed", error, "Unable to claim tutorial reward");
  } finally {
    timer.log("POST /api/tutorial-quests/claim");
  }
}
