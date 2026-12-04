import { beforeEach, describe, expect, it, vi } from "vitest";
import type { SQLWrapper } from "drizzle-orm";
import { PgDialect } from "drizzle-orm/pg-core";

vi.mock("@/lib/auth", () => ({ auth: { api: { getSession: vi.fn() } } }));
vi.mock("@/lib/db", () => ({ db: { execute: vi.fn() } }));

import { auth } from "@/lib/auth";
import { db } from "@/lib/db";
import { GET } from "./route";

const request = () => new Request("http://test/api/leaderboards");
const row = (metric = "troops", userId = "u1", position = "1", rank = "1", value = "275.5") =>
  ({ metric, user_id: userId, name: "Alex", position, rank, value });

beforeEach(() => {
  vi.clearAllMocks();
  vi.mocked(auth.api.getSession).mockResolvedValue({ user: { id: "u1" }, session: {} } as never);
  vi.mocked(db.execute).mockResolvedValue([] as never);
});

describe("GET /api/leaderboards", () => {
  it("requires authentication before querying leaderboard data", async () => {
    vi.mocked(auth.api.getSession).mockResolvedValueOnce(null);
    expect((await GET(request())).status).toBe(401);
    expect(db.execute).toHaveBeenCalledTimes(1);
  });

  it("returns both boards, numeric totals, tied ranks and the requester outside the top fifty", async () => {
    vi.mocked(db.execute).mockResolvedValueOnce([] as never).mockResolvedValueOnce([
      row("troops", "u2", "1", "1"), row("troops", "u3", "2", "1"),
      row("troops", "u1", "70", "69", "0"), row("coinsEarned", "u1", "1", "1", "1250"),
    ] as never);
    const response = await GET(request());
    expect(response.headers.get("cache-control")).toBe("private, no-store");
    expect(await response.json()).toEqual({
      troops: {
        leaders: [
          { userId: "u2", name: "Alex", rank: 1, value: 275.5 },
          { userId: "u3", name: "Alex", rank: 1, value: 275.5 },
        ],
        currentPlayer: { userId: "u1", name: "Alex", rank: 69, value: 0 },
      },
      coinsEarned: {
        leaders: [{ userId: "u1", name: "Alex", rank: 1, value: 1250 }],
        currentPlayer: { userId: "u1", name: "Alex", rank: 1, value: 1250 },
      },
    });
  });

  it("returns empty boards when no players remain", async () => {
    expect(await (await GET(request())).json()).toEqual({
      troops: { leaders: [], currentPlayer: null }, coinsEarned: { leaders: [], currentPlayer: null },
    });
  });

  it("aggregates before ranking the full population and limits by deterministic position", async () => {
    await GET(request());
    const [statement] = vi.mocked(db.execute).mock.calls[1];
    const query = new PgDialect().sqlToQuery((statement as SQLWrapper).getSQL());
    expect(query.sql).toContain('sum("hex_visit"."score")');
    expect(query.sql).toContain('left join troop_totals');
    expect(query.sql).toContain('"user"."total_earnings"');
    expect(query.sql).toContain("rank() over (partition by metric order by value desc)");
    expect(query.sql).toContain("row_number() over (partition by metric order by value desc, user_id)");
    expect(query.sql).toContain("from ranked where position <= 50 or user_id = $1");
    expect(query.sql).not.toContain("round(");
    expect(query.params).toEqual(["u1"]);
  });

  it.each(["NaN", "Infinity", "-1"])("rejects invalid totals: %s", async (value) => {
    const logger = vi.spyOn(console, "error").mockImplementation(() => {});
    try {
      vi.mocked(db.execute).mockResolvedValueOnce([] as never).mockResolvedValueOnce([row("troops", "u1", "1", "1", value)] as never);
      expect((await GET(request())).status).toBe(500);
    } finally {
      logger.mockRestore();
    }
  });

  it("does not expose database errors", async () => {
    const logger = vi.spyOn(console, "error").mockImplementation(() => {});
    try {
      vi.mocked(db.execute).mockResolvedValueOnce([] as never).mockRejectedValueOnce(new Error("private SQL"));
      const response = await GET(request());
      expect(response.status).toBe(500);
      expect(await response.json()).toEqual({ error: "Unable to load leaderboards" });
    } finally {
      logger.mockRestore();
    }
  });
});
