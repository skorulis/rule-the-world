import { NextResponse } from "next/server";
import { jsonError, RequestTimer, serverError } from "@/lib/api/route-helpers";
import { snapshotDay } from "@/lib/snapshots/daily-snapshots";

export const dynamic = "force-dynamic";
export const maxDuration = 300;

export async function GET(request: Request) {
  const secret = process.env.CRON_SECRET;
  if (secret && request.headers.get("authorization") !== `Bearer ${secret}`) {
    return jsonError("Unauthorized", 401);
  }
  const timer = new RequestTimer();
  try {
    const result = await timer.time("snapshots", () => snapshotDay());
    return NextResponse.json(result, { headers: { "Cache-Control": "private, no-store" } });
  } catch (error) {
    return serverError("Cron user snapshots failed", error, "Unable to snapshot user progress");
  } finally {
    timer.log("GET /api/cron/user_snapshots");
  }
}
