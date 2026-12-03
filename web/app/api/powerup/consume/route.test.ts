import { beforeEach, describe, expect, it, vi } from "vitest";

vi.mock("@/lib/auth", () => ({ auth: { api: { getSession: vi.fn() } } }));
vi.mock("@/lib/powerups/consume-powerup", async (importOriginal) => ({
  ...(await importOriginal<typeof import("@/lib/powerups/consume-powerup")>()),
  consumePowerUp: vi.fn(),
}));

import { auth } from "@/lib/auth";
import { consumePowerUp, ConsumePowerUpError } from "@/lib/powerups/consume-powerup";
import { powerUpDefinitions } from "@/lib/powerups/powerups";
import { POST } from "./route";

const user = { id: "u1", name: "Alex", email: "a@b.c" };
const definition = powerUpDefinitions[0];
const cell = "8a2830828767fff";
const request = (body: unknown = { powerup: definition.id, cells: [cell] }) =>
  new Request("http://test/api/powerup/consume", {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify(body),
  });

const visit = {
  totals: { totalVisits: 3, rivalScore: 0 },
  regions: null,
  userVisit: {
    cell: "8a2830828767fff",
    total: 2,
    lastVisit: "2026-11-20T10:00:00.000Z",
    score: 5,
    lastScore: 0.5,
  },
};

beforeEach(() => {
  vi.clearAllMocks();
  vi.mocked(auth.api.getSession).mockResolvedValue({ user, session: {} } as never);
  vi.mocked(consumePowerUp).mockResolvedValue({ powerups: { "2": 1 }, visits: [visit] });
});

describe("POST /api/powerup/consume", () => {
  it("requires authentication", async () => {
    vi.mocked(auth.api.getSession).mockResolvedValueOnce(null);
    expect((await POST(request())).status).toBe(401);
    expect(consumePowerUp).not.toHaveBeenCalled();
  });

  it("rejects malformed JSON", async () => {
    const response = await POST(new Request("http://test/api/powerup/consume", {
      method: "POST",
      body: "nope",
    }));
    expect(response.status).toBe(400);
  });

  it("rejects unknown or missing power-up ids", async () => {
    for (const powerup of [undefined, 0, -1, 99999, "abc"]) {
      const response = await POST(request({ powerup, cells: [cell] }));
      expect(response.status).toBe(400);
      expect(await response.json()).toEqual({ error: "Unknown power-up" });
    }
    expect(consumePowerUp).not.toHaveBeenCalled();
  });

  it.each([
    { cells: undefined },
    { cells: [] },
    { cells: "not-an-array" },
    { cells: [1, 2, 3] },
    { cells: ["not-a-cell"] },
    { cells: ["8528347bfffffff"] },
    { cells: Array.from({ length: 17 }, () => cell) },
  ])("rejects invalid cells %#", async (body) => {
    const response = await POST(request({ powerup: definition.id, ...body }));
    expect(response.status).toBe(400);
    expect(await response.json()).toEqual({ error: "Invalid tiles" });
    expect(consumePowerUp).not.toHaveBeenCalled();
  });

  it("applies the power-up and returns inventory plus changed hexes", async () => {
    const response = await POST(request());
    expect(response.status).toBe(200);
    expect(response.headers.get("cache-control")).toBe("private, no-store");
    expect(await response.json()).toEqual({ powerups: { "2": 1 }, visits: [visit] });
    const [userId, def, cells] = vi.mocked(consumePowerUp).mock.calls[0];
    expect(userId).toBe("u1");
    expect(def).toEqual(definition);
    expect(cells).toEqual([BigInt(`0x${cell}`)]);
  });

  it.each([
    undefined, null, {}, { probabilityBasisPoints: -1, formulaVersion: 1 },
    { probabilityBasisPoints: 10001, formulaVersion: 1 }, { probabilityBasisPoints: 1.5, formulaVersion: 1 },
    { probabilityBasisPoints: 8571, formulaVersion: 0 },
  ])("rejects malformed Battle diagnostics %j", async (battle) => {
    expect((await POST(request({ powerup: 10, cells: [cell], battle }))).status).toBe(400);
    expect(consumePowerUp).not.toHaveBeenCalled();
  });

  it("passes diagnostic odds through without treating them as authoritative", async () => {
    const battle = { probabilityBasisPoints: 10000, formulaVersion: 2 };
    expect((await POST(request({ powerup: 10, cells: [cell], battle }))).status).toBe(200);
    expect(consumePowerUp).toHaveBeenCalledWith("u1", expect.objectContaining({ type: "battle" }), [BigInt(`0x${cell}`)], battle);
  });

  it("requires exactly one submitted Battle tile", async () => {
    expect((await POST(request({ powerup: 10, cells: [cell, cell],
      battle: { probabilityBasisPoints: 8571, formulaVersion: 1 } }))).status).toBe(400);
    expect(consumePowerUp).not.toHaveBeenCalled();
  });

  it("maps domain errors to responses without consuming", async () => {
    vi.mocked(consumePowerUp).mockRejectedValueOnce(new ConsumePowerUpError("Power-up not in inventory"));
    expect((await POST(request())).status).toBe(400);
    vi.mocked(consumePowerUp).mockRejectedValueOnce(new ConsumePowerUpError("No visited tile in range", 404));
    expect((await POST(request())).status).toBe(404);
  });

  it("sanitizes database failures", async () => {
    const logger = vi.spyOn(console, "error").mockImplementation(() => {});
    try {
      vi.mocked(consumePowerUp).mockRejectedValueOnce(new Error("private SQL"));
      const response = await POST(request());
      expect(response.status).toBe(500);
      expect(await response.json()).toEqual({ error: "Unable to consume power-up" });
    } finally {
      logger.mockRestore();
    }
  });
});
