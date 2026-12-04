import { beforeEach, describe, expect, it, vi } from "vitest";

vi.mock("@/lib/auth", () => ({ auth: { api: { getSession: vi.fn() } } }));
vi.mock("@/lib/db", () => ({ db: { execute: vi.fn() } }));

import { auth } from "@/lib/auth";
import { db } from "@/lib/db";
import { GET } from "./route";

const user = { id: "u1", name: "Alex", email: "a@b.c", createdAt: new Date("2026-01-02T03:04:05.000Z") };
const request = () => new Request("http://test/api/me/stats");

// requireSession performs a `select 1` connectivity check before the queries.
const mockQueries = (...rows: unknown[][]) => {
  const mocked = vi.mocked(db.execute);
  mocked.mockResolvedValueOnce([] as never);
  for (const row of rows) mocked.mockResolvedValueOnce(row as never);
};

beforeEach(() => {
  vi.clearAllMocks();
  vi.mocked(auth.api.getSession).mockResolvedValue({ user, session: {} } as never);
  vi.mocked(db.execute).mockResolvedValue([] as never);
});

describe("GET /api/me/stats", () => {
  it("requires authentication before querying", async () => {
    vi.mocked(auth.api.getSession).mockResolvedValueOnce(null);
    expect((await GET(request())).status).toBe(401);
    // Only the connectivity check runs.
    expect(db.execute).toHaveBeenCalledTimes(1);
  });

  it("returns player and game stats", async () => {
    mockQueries(
      [{ day: "2026-11-30" }, { day: "2026-11-29" }, { day: "2026-11-27" }],
      [{ total_visits: "340", troops: "275.5", coins_earned: 1250, stipend_coins_earned: 200, boxes_purchased: 3 }],
      [{ suburbs: "8", states: "2", countries: "1" }],
      [{ players: "57", tiles: "12040", troops: "18450.75" }],
    );
    const response = await GET(request());
    expect(response.status).toBe(200);
    expect(response.headers.get("cache-control")).toBe("private, no-store");
    expect(await response.json()).toEqual({
      player: {
        daysPlayed: 3,
        totalVisits: 340,
        troops: 275.5,
        coinsEarned: 1250,
        stipendCoinsEarned: 200,
        boxesPurchased: 3,
        memberSince: "2026-01-02T03:04:05.000Z",
        currentStreak: expect.any(Number),
        regionsVisited: { suburb: 8, state: 2, country: 1 },
      },
      game: { totalPlayers: 57, totalTilesVisited: 12040, totalTroops: 18450.75 },
    });
  });

  it("counts a streak ending yesterday", async () => {
    const today = new Date();
    const fmt = (date: Date) => date.toISOString().slice(0, 10);
    const yesterday = new Date(today); yesterday.setUTCDate(yesterday.getUTCDate() - 1);
    const twoDaysAgo = new Date(today); twoDaysAgo.setUTCDate(twoDaysAgo.getUTCDate() - 2);
    const fourDaysAgo = new Date(today); fourDaysAgo.setUTCDate(fourDaysAgo.getUTCDate() - 4);
    mockQueries(
      [{ day: fmt(yesterday) }, { day: fmt(twoDaysAgo) }, { day: fmt(fourDaysAgo) }],
      [{ total_visits: "10", coins_earned: 0, boxes_purchased: 0 }],
      [{ suburbs: "0", states: "0", countries: "0" }],
      [{ players: "1", tiles: "5" }],
    );
    const body = await (await GET(request())).json();
    expect(body.player.currentStreak).toBe(2);
    expect(body.player.daysPlayed).toBe(3);
  });

  it("counts a streak including today", async () => {
    const fmt = (date: Date) => date.toISOString().slice(0, 10);
    const today = new Date();
    mockQueries(
      [{ day: fmt(today) }],
      [{ total_visits: "1", coins_earned: 0, boxes_purchased: 0 }],
      [{ suburbs: "0", states: "0", countries: "0" }],
      [{ players: "1", tiles: "1" }],
    );
    const body = await (await GET(request())).json();
    expect(body.player.currentStreak).toBe(1);
  });

  it("returns zero streak when there are no recent visits", async () => {
    mockQueries(
      [{ day: "2020-01-01" }],
      [{ total_visits: "1", coins_earned: 0, boxes_purchased: 0 }],
      [{ suburbs: "0", states: "0", countries: "0" }],
      [{ players: "1", tiles: "1" }],
    );
    const body = await (await GET(request())).json();
    expect(body.player.currentStreak).toBe(0);
  });

  it("defaults missing aggregates to zero", async () => {
    mockQueries([], [], [], []);
    const response = await GET(request());
    expect(response.status).toBe(200);
    const body = await response.json();
    expect(body.player.totalVisits).toBe(0);
    expect(body.player.troops).toBe(0);
    expect(body.game.totalTroops).toBe(0);
    expect(body.player.coinsEarned).toBe(0);
    expect(body.player.stipendCoinsEarned).toBe(0);
    expect(body.game.totalPlayers).toBe(0);
  });

  it("sanitizes database failures", async () => {
    const logger = vi.spyOn(console, "error").mockImplementation(() => {});
    try {
      vi.mocked(db.execute).mockRejectedValue(new Error("private SQL"));
      const response = await GET(request());
      expect(response.status).toBe(500);
      expect(await response.json()).toEqual({ error: "Unable to load stats" });
    } finally {
      logger.mockRestore();
    }
  });
});
