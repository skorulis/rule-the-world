import { and, eq } from "drizzle-orm";
import { NextResponse } from "next/server";
import { deviceToken } from "@/db/schema";
import { jsonError, readJsonBody, RequestTimer, requireSession, serverError } from "@/lib/api/route-helpers";
import { db } from "@/lib/db";

export const dynamic = "force-dynamic";

const maxTokenLength = 256;
const environments = new Set(["development", "production"]);

function parseToken(value: unknown): string | null {
  if (typeof value !== "string") return null;
  const token = value.trim();
  return token.length > 0 && token.length <= maxTokenLength ? token : null;
}

export async function POST(request: Request) {
  const timer = new RequestTimer();
  try {
    const session = await requireSession(request, timer);
    if (session instanceof NextResponse) return session;

    const body = await readJsonBody<{ token?: unknown; environment?: unknown; enabled?: unknown }>(request);
    if (body instanceof NextResponse) return body;
    const token = parseToken(body.token);
    if (!token) return jsonError("Invalid token", 400);
    const environment =
      typeof body.environment === "string" && environments.has(body.environment)
        ? body.environment
        : "development";
    const enabled = typeof body.enabled === "boolean" ? body.enabled : undefined;

    await timer.time("upsert", () =>
      db.insert(deviceToken).values({
        token, userId: session.user.id, environment,
        ...(enabled === undefined ? {} : { enabled }),
      })
        .onConflictDoUpdate({
          target: deviceToken.token,
          // Preserve an existing opt-out on routine re-registrations; `enabled` is
          // only updated when the client explicitly sends it.
          set: {
            userId: session.user.id, environment, lastSeenAt: new Date(),
            ...(enabled === undefined ? {} : { enabled }),
          },
        }));
    return NextResponse.json({ registered: true }, { headers: { "Cache-Control": "private, no-store" } });
  } catch (error) {
    return serverError("Device token registration failed", error, "Unable to register device token");
  } finally {
    timer.log("POST /api/device-tokens");
  }
}

export async function DELETE(request: Request) {
  const timer = new RequestTimer();
  try {
    const session = await requireSession(request, timer);
    if (session instanceof NextResponse) return session;

    const body = await readJsonBody<{ token?: unknown }>(request);
    if (body instanceof NextResponse) return body;
    const token = parseToken(body.token);
    if (!token) return jsonError("Invalid token", 400);

    await timer.time("delete", () =>
      db.delete(deviceToken)
        .where(and(eq(deviceToken.token, token), eq(deviceToken.userId, session.user.id))));
    return NextResponse.json({ deleted: true }, { headers: { "Cache-Control": "private, no-store" } });
  } catch (error) {
    return serverError("Device token removal failed", error, "Unable to remove device token");
  } finally {
    timer.log("DELETE /api/device-tokens");
  }
}
