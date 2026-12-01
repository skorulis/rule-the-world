import { sql } from "drizzle-orm";
import { NextResponse } from "next/server";
import { deviceToken } from "@/db/schema";
import { jsonError, RequestTimer, requireSession, serverError } from "@/lib/api/route-helpers";
import { db } from "@/lib/db";
import { createPushSender, isPushConfigured, type PushEnvironment } from "@/lib/notifications/apns";

export const dynamic = "force-dynamic";
export const maxDuration = 60;

/**
 * Sends a test push to the signed-in user's enabled device tokens so the
 * client debug menu can verify APNs wiring end to end.
 */
export async function POST(request: Request) {
  const timer = new RequestTimer();
  try {
    const session = await requireSession(request, timer);
    if (session instanceof NextResponse) return session;
    if (!isPushConfigured()) {
      return jsonError("APNs credentials not configured", 503);
    }

    const devices = await timer.time("tokens", () =>
      db
        .select({ token: deviceToken.token, environment: deviceToken.environment })
        .from(deviceToken)
        .where(sql`${deviceToken.userId} = ${session.user.id} and ${deviceToken.enabled}`));
    if (!devices.length) {
      return jsonError("No enabled device tokens registered", 400);
    }

    const sender = createPushSender();
    const results: { sent: number; failed: number; reasons: string[] } = { sent: 0, failed: 0, reasons: [] };
    try {
      for (const device of devices) {
        const outcome = await timer.time("send", () =>
          sender.send(
            { token: device.token, environment: device.environment as PushEnvironment },
            "This is a test push from the debug menu.",
          ));
        if (outcome.result === "sent") results.sent += 1;
        else {
          results.failed += 1;
          if (outcome.reason) results.reasons.push(outcome.reason);
        }
      }
    } finally {
      await sender.close();
    }
    return NextResponse.json({ tokens: devices.length, ...results }, {
      status: results.sent ? 200 : 502,
      headers: { "Cache-Control": "private, no-store" },
    });
  } catch (error) {
    return serverError("Debug test push failed", error, "Unable to send test push");
  } finally {
    timer.log("POST /api/debug/test_push");
  }
}
