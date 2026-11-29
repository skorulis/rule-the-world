import { NextResponse } from "next/server";
import { jsonError, RequestTimer, requireSession, serverError } from "@/lib/api/route-helpers";
import { ingestVisits } from "@/lib/visits/ingest-visits";
import { parseVisitBatch, readVisitBody, VisitBatchError } from "@/lib/visits/visit-batch";

export const maxDuration = 60;

export async function POST(request: Request) {
  const timer = new RequestTimer();
  try {
    const session = await requireSession(request, timer);
    if (session instanceof NextResponse) return session;
    const batch = parseVisitBatch(await readVisitBody(request));
    const result = await timer.time("ingest", () => ingestVisits(session.user.id, batch));
    return NextResponse.json(result);
  } catch (error) {
    if (error instanceof VisitBatchError) return jsonError(error.message, error.status);
    return serverError("Visit batch upload failed", undefined, "Unable to upload visits");
  } finally {
    timer.log("POST /api/hex-visits/batch");
  }
}
