import { NextResponse } from "next/server";
import { jsonError, RequestTimer, serverError } from "@/lib/api/route-helpers";
import { calculateRankings } from "@/lib/rankings/calculate-rankings";

export const dynamic = "force-dynamic";
export const maxDuration = 300;

export async function GET(request: Request) {
  const secret = process.env.CRON_SECRET;
  if (secret && request.headers.get("authorization") !== `Bearer ${secret}`) {
    return jsonError("Unauthorized", 401);
  }
  const timer = new RequestTimer();
  try {
    const result = await timer.time("rankings", () => calculateRankings());
    return NextResponse.json(result, { headers: { "Cache-Control": "private, no-store" } });
  } catch (error) {
    return serverError("Cron calculate rankings failed", error, "Unable to calculate rankings");
  } finally {
    timer.log("GET /api/cron/calculate_rankings");
  }
}
