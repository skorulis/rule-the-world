import { beforeEach, describe, expect, it, vi } from "vitest";

vi.mock("@/lib/auth", () => ({ auth: { api: { getSession: vi.fn() } } }));
vi.mock("@/lib/powerups/battle-context", () => ({ loadBattleContext: vi.fn() }));

import { auth } from "@/lib/auth";
import { loadBattleContext } from "@/lib/powerups/battle-context";
import { GET } from "./route";

const cell = "8a2830828767fff";
const request = (value = cell) => new Request(`http://test/api/powerup/battle-preview?cell=${value}`);
const context = { cell, eligible: true, formulaVersion: 1,
  attackerScore: 0, defenderScore: 1, attackerNeighbors: 0, defenderNeighbors: 0 };

beforeEach(() => {
  vi.resetAllMocks();
  vi.mocked(auth.api.getSession).mockResolvedValue({ user: { id: "u1" }, session: {} } as never);
  vi.mocked(loadBattleContext).mockResolvedValue({ context, defenderIds: ["private-defender-id"] });
});

describe("Battle preview", () => {
  it("requires authentication", async () => {
    vi.mocked(auth.api.getSession).mockResolvedValueOnce(null);
    expect((await GET(request())).status).toBe(401);
    expect(loadBattleContext).not.toHaveBeenCalled();
  });

  it.each(["", "not-a-cell", "8528347bfffffff"])("rejects invalid target %s", async (value) => {
    expect((await GET(request(value))).status).toBe(400);
    expect(loadBattleContext).not.toHaveBeenCalled();
  });

  it("returns only raw calculation inputs, with no ownership identities or cached outcomes", async () => {
    const response = await GET(request());
    expect(response.status).toBe(200);
    expect(response.headers.get("cache-control")).toBe("private, no-store");
    expect(await response.json()).toEqual(context);
    expect(loadBattleContext).toHaveBeenCalledWith("u1", BigInt(`0x${cell}`));
  });
});
