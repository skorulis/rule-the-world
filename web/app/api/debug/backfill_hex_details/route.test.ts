import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";

vi.mock("@/lib/regions/backfill-hex-details", () => ({ backfillHexDetails: vi.fn() }));
vi.mock("@/lib/rankings/calculate-rankings", () => ({ calculateRankings: vi.fn() }));

import { calculateRankings } from "@/lib/rankings/calculate-rankings";
import { backfillHexDetails } from "@/lib/regions/backfill-hex-details";
import { GET, POST } from "./route";

beforeEach(() => {
  vi.clearAllMocks();
  vi.mocked(backfillHexDetails).mockResolvedValue({
    scanned: 10, inserted: 3, updated: 1, durationMs: 5,
  });
  vi.mocked(calculateRankings).mockResolvedValue({
    regions: 4, players: 2, assignments: 6, durationMs: 7,
  });
});

afterEach(() => vi.restoreAllMocks());

describe("GET /api/debug/backfill_hex_details", () => {
  it("backfills hex details then recalculates rankings without caching", async () => {
    const response = await GET();
    expect(backfillHexDetails).toHaveBeenCalledTimes(1);
    expect(calculateRankings).toHaveBeenCalledTimes(1);
    expect(response.status).toBe(200);
    expect(response.headers.get("cache-control")).toBe("private, no-store");
    expect(await response.json()).toEqual({
      backfill: { scanned: 10, inserted: 3, updated: 1, durationMs: 5 },
      rankings: { regions: 4, players: 2, assignments: 6, durationMs: 7 },
    });
  });

  it("sanitizes backfill failures", async () => {
    vi.spyOn(console, "error").mockImplementation(() => {});
    vi.mocked(backfillHexDetails).mockRejectedValueOnce(new Error("private SQL"));
    const response = await GET();
    expect(response.status).toBe(500);
    expect(await response.json()).toEqual({ error: "Unable to backfill hex details" });
    expect(calculateRankings).not.toHaveBeenCalled();
  });
});

describe("POST /api/debug/backfill_hex_details", () => {
  it("matches GET", async () => {
    expect(POST).toBe(GET);
  });
});
