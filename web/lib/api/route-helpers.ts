import { sql } from "drizzle-orm";
import { NextResponse } from "next/server";
import { auth } from "@/lib/auth";
import { db } from "@/lib/db";

export type Session = NonNullable<
  Awaited<ReturnType<typeof auth.api.getSession>>
>;

export function jsonError(error: string, status: number): NextResponse {
  return NextResponse.json({ error }, { status });
}

export function serverError(
  logMessage: string,
  error: unknown,
  publicMessage: string = logMessage,
): NextResponse {
  console.error(logMessage, error);
  return jsonError(publicMessage, 500);
}

/**
 * Records named spans across a request so per-route latency can be broken down
 * (auth lookup vs DB work vs total). Log lines look like:
 * `[timing] GET /api/me auth=42ms regions=180ms total=310ms region=syd1`
 */
export class RequestTimer {
  private readonly startedAt = performance.now();
  private readonly spans: { label: string; ms: number }[] = [];

  /** Times an async operation and records it under `label`. */
  async time<T>(label: string, work: () => Promise<T>): Promise<T> {
    const start = performance.now();
    try {
      return await work();
    } finally {
      this.spans.push({ label, ms: Math.round(performance.now() - start) });
    }
  }

  elapsedMs(): number {
    return Math.round(performance.now() - this.startedAt);
  }

  /** Emits a single summary line; call in a `finally` so errors are timed too. */
  log(route: string): void {
    const spanText = this.spans.map((s) => `${s.label}=${s.ms}ms`).join(" ");
    const region = process.env.VERCEL_REGION ?? "local";
    console.log(
      `[timing] ${route} ${spanText} total=${this.elapsedMs()}ms region=${region}`,
    );
  }
}

/** Returns the signed-in session, or a 401 response to return as-is. */
export async function requireSession(
  request: Request,
  timer?: RequestTimer,
): Promise<Session | NextResponse> {
  // `connect` isolates pool connection establishment (TLS handshake, Neon
  // autosuspend wake-up) from the actual auth queries that follow.
  if (timer) await timer.time("connect", () => db.execute(sql`select 1`));
  const session = await (timer
    ? timer.time("auth", () => auth.api.getSession({ headers: request.headers }))
    : auth.api.getSession({ headers: request.headers }));
  if (!session?.user.id) {
    return jsonError("Unauthorized", 401);
  }
  return session;
}

/** Parses the JSON body, or returns a 400 response to return as-is. */
export async function readJsonBody<T = Record<string, unknown>>(
  request: Request,
): Promise<T | NextResponse> {
  try {
    return (await request.json()) as T;
  } catch {
    return jsonError("Invalid JSON body", 400);
  }
}

/** Accepts a positive integer as a number or numeric string (route params, JSON ids). */
export function parsePositiveId(value: unknown): number | null {
  const id =
    typeof value === "number"
      ? value
      : typeof value === "string" && value.trim() !== ""
        ? Number(value)
        : NaN;
  return Number.isInteger(id) && id > 0 ? id : null;
}

export type OptionalTextResult =
  | { ok: true; value: string | null }
  | { ok: false; reason: "invalid" | "tooLong" };

/** Optional free text: trimmed, empty becomes null, capped at `maxLength`. */
export function parseOptionalText(
  value: unknown,
  maxLength: number,
): OptionalTextResult {
  if (value === undefined || value === null) {
    return { ok: true, value: null };
  }
  if (typeof value !== "string") {
    return { ok: false, reason: "invalid" };
  }

  const trimmed = value.trim();
  if (trimmed.length > maxLength) {
    return { ok: false, reason: "tooLong" };
  }
  return { ok: true, value: trimmed.length > 0 ? trimmed : null };
}
