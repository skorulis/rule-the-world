import { beforeEach, describe, expect, it, vi } from "vitest";
import { PgDialect } from "drizzle-orm/pg-core";
import type { SQLWrapper } from "drizzle-orm";

vi.mock("@/lib/auth", () => ({ auth: { api: { getSession: vi.fn() } } }));
vi.mock("@/lib/db", () => ({ db: { execute: vi.fn() } }));

import { auth } from "@/lib/auth";
import { db } from "@/lib/db";
import { GET } from "./route";

const request = () => new Request("http://test/api/me/events", { method: "GET" });
const eventQuery = () => {
  const call = vi.mocked(db.execute).mock.calls.find(([statement]) =>
    typeof statement !== "string" &&
    new PgDialect().sqlToQuery((statement as SQLWrapper).getSQL()).sql.includes('"player_event"'));
  if (!call) return undefined;
  return new PgDialect().sqlToQuery((call[0] as SQLWrapper).getSQL());
};

beforeEach(() => {
  vi.resetAllMocks();
  vi.mocked(auth.api.getSession).mockResolvedValue({ user: { id: "u1" }, session: {} } as never);
  vi.mocked(db.execute).mockResolvedValue([] as never);
});

describe("GET /api/me/events", () => {
  it("requires authentication before querying", async () => {
    vi.mocked(auth.api.getSession).mockResolvedValueOnce(null);
    expect((await GET(request())).status).toBe(401);
    expect(eventQuery()).toBeUndefined();
  });

  it("returns the player's recent events newest-first", async () => {
    vi.mocked(db.execute).mockResolvedValueOnce([
      { id: "2", at: new Date("2026-11-25T12:00:00Z"), message: '{"type":"rank_change","direction":"gained","rank":1,"regionType":"global","region":1}' },
      { id: "1", at: new Date("2026-11-24T12:00:00Z"), message: '{"type":"rank_change","direction":"lost","rank":5,"regionType":"country","region":42}' },
    ] as never);
    const response = await GET(request());
    expect(response.status).toBe(200);
    expect(response.headers.get("cache-control")).toBe("private, no-store");
    expect(await response.json()).toEqual({
      events: [
        { id: 2, at: "2026-11-25T12:00:00.000Z", message: '{"type":"rank_change","direction":"gained","rank":1,"regionType":"global","region":1}' },
        { id: 1, at: "2026-11-24T12:00:00.000Z", message: '{"type":"rank_change","direction":"lost","rank":5,"regionType":"country","region":42}' },
      ],
    });
    const read = eventQuery();
    expect(read?.sql).toContain('from "player_event"');
    expect(read?.sql).toContain('"player_event"."user_id" =');
    expect(read?.sql).toContain("interval '7 days'");
    expect(read?.sql).toContain("order by");
    expect(read?.params).toEqual(["u1", 200]);
  });

  it("returns an empty list when there are no events", async () => {
    const response = await GET(request());
    expect(await response.json()).toEqual({ events: [] });
  });

  it("sanitizes database failures", async () => {
    const logger = vi.spyOn(console, "error").mockImplementation(() => {});
    try {
      vi.mocked(db.execute).mockRejectedValueOnce(new Error("private SQL"));
      const response = await GET(request());
      expect(response.status).toBe(500);
      expect(await response.json()).toEqual({ error: "Unable to load activity" });
    } finally {
      logger.mockRestore();
    }
  });
});
