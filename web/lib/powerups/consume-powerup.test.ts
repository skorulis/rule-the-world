import { beforeEach, describe, expect, it, vi } from "vitest";

vi.mock("@/lib/db", () => ({ db: { transaction: vi.fn() } }));
vi.mock("@/lib/visits/hex-info", () => ({ getHexInfos: vi.fn() }));
vi.mock("@/lib/quests/progress", () => ({ recordQuestActivity: vi.fn() }));
vi.mock("./resolve-battle", () => ({ resolveBattle: vi.fn() }));

import { user } from "@/db/auth-schema";
import { hexVisit } from "@/db/schema";
import { db } from "@/lib/db";
import { getHexInfos } from "@/lib/visits/hex-info";
import { recordQuestActivity } from "@/lib/quests/progress";
import { consumePowerUp } from "./consume-powerup";
import { powerUpDefinition } from "./powerups";
import { resolveBattle } from "./resolve-battle";

const cell = BigInt("0x8a2830828767fff");
const otherCell = cell + BigInt(1);
const infiltrate = powerUpDefinition(1)!;
const changed = { totals: { totalVisits: 1, rivalScore: 4 }, regions: null, userVisit: null };

function transaction(powerups: Record<string, number> = { "1": 2 }) {
  const where = vi.fn().mockResolvedValue(undefined);
  const set = vi.fn().mockReturnValue({ where });
  const onConflictDoUpdate = vi.fn().mockResolvedValue(undefined);
  const values = vi.fn().mockReturnValue({ onConflictDoUpdate });
  const tx = {
    execute: vi.fn().mockResolvedValue([]),
    select: vi.fn()
      .mockReturnValueOnce({ from: () => ({ where: () => ({ for: vi.fn().mockResolvedValue([{ id: "u1", powerups }]) }) }) })
      .mockReturnValue({ from: () => ({ where: vi.fn().mockResolvedValue([{ cell }]) }) }),
    insert: vi.fn().mockReturnValue({ values }),
    update: vi.fn().mockReturnValue({ set }),
  };
  vi.mocked(db.transaction).mockImplementation(async (callback) => callback(tx as never));
  return { tx, set, values, onConflictDoUpdate };
}

beforeEach(() => {
  vi.clearAllMocks();
  vi.mocked(getHexInfos).mockResolvedValue(new Map([[cell, changed]]));
});

describe("consumePowerUp", () => {
  it("upserts the bonus onto every supplied cell and decrements inventory", async () => {
    const { tx, set, values, onConflictDoUpdate } = transaction();
    const result = await consumePowerUp("u1", infiltrate, [cell, otherCell]);
    expect(recordQuestActivity).toHaveBeenCalledWith(tx, "u1", [
      { cell, timestamp: expect.any(Date) }, { cell: otherCell, timestamp: expect.any(Date) },
    ], new Set([otherCell]), expect.any(Date));
    expect(tx.insert).toHaveBeenCalledWith(hexVisit);
    expect(values).toHaveBeenCalledWith([
      { userId: "u1", cell, lastVisit: new Date(0), score: "1" },
      { userId: "u1", cell: otherCell, lastVisit: new Date(0), score: "1" },
    ]);
    expect(onConflictDoUpdate).toHaveBeenCalledWith({
      target: [hexVisit.userId, hexVisit.cell],
      set: { score: expect.anything() },
    });
    expect(tx.update).toHaveBeenCalledWith(user);
    expect(set).toHaveBeenCalledWith({ powerups: { "1": 1 } });
    expect(getHexInfos).toHaveBeenCalledWith("u1", [cell, otherCell], tx);
    expect(result).toEqual({ powerups: { "1": 1 }, visits: [changed, {
      totals: null, regions: null, userVisit: null,
    }] });
  });

  it.each(["success", "failure"])("spends Attack on %s and returns a cell even without an attacker visit", async (outcome) => {
    const { tx, set } = transaction({ "10": 1 });
    const battle = { cell: cell.toString(16), outcome, probabilityBasisPoints: 8571, formulaVersion: 1 };
    vi.mocked(resolveBattle).mockResolvedValueOnce(battle);
    const diagnostics = { probabilityBasisPoints: 8571, formulaVersion: 1 };
    const result = await consumePowerUp("u1", powerUpDefinition(10)!, [cell], diagnostics);
    expect(result.battle).toEqual(battle);
    expect(result.visits[0].cell).toBe(cell.toString(16));
    expect(set).toHaveBeenCalledWith({ powerups: {} });
    expect(tx.insert).not.toHaveBeenCalled();
    expect(tx.execute.mock.invocationCallOrder[0]).toBeLessThan(tx.select.mock.invocationCallOrder[0]);
    expect(resolveBattle).toHaveBeenCalledWith(tx, "u1", cell, 6, diagnostics, undefined);
  });

  it("does not spend inventory when Battle target becomes invalid", async () => {
    const { set } = transaction({ "10": 1 });
    vi.mocked(resolveBattle).mockResolvedValueOnce(null);
    await expect(consumePowerUp("u1", powerUpDefinition(10)!, [cell],
      { probabilityBasisPoints: 8571, formulaVersion: 1 })).rejects.toMatchObject({ status: 409 });
    expect(set).not.toHaveBeenCalled();
  });

  it("removes the inventory entry when the last unit is consumed", async () => {
    const { set } = transaction({ "1": 1 });
    const result = await consumePowerUp("u1", infiltrate, [cell]);
    expect(set).toHaveBeenCalledWith({ powerups: {} });
    expect(result.powerups).toEqual({});
  });

  it("dedupes cells and clamps to the definition's square count", async () => {
    const { values } = transaction({ "1": 1 });
    const extras = Array.from({ length: 5 }, (_, index) => cell + BigInt(index + 1));
    await consumePowerUp("u1", infiltrate, [cell, cell, ...extras]);
    const inserted = vi.mocked(values).mock.calls[0][0] as { cell: bigint }[];
    expect(inserted.map((row) => row.cell)).toEqual([cell, ...extras.slice(0, 2)]);
    expect(getHexInfos).toHaveBeenCalledWith("u1", [cell, ...extras.slice(0, 2)], expect.anything());
  });

  it("rejects an empty cell list before touching the database", async () => {
    await expect(consumePowerUp("u1", infiltrate, [])).rejects.toMatchObject({
      status: 400, message: "No target tiles supplied",
    });
    expect(db.transaction).not.toHaveBeenCalled();
  });

  it("does not consume when the power-up is not in inventory", async () => {
    const { tx } = transaction({ "2": 3 });
    await expect(consumePowerUp("u1", infiltrate, [cell])).rejects.toMatchObject({
      status: 400, message: "Power-up not in inventory",
    });
    expect(recordQuestActivity).not.toHaveBeenCalled();
    expect(tx.insert).not.toHaveBeenCalled();
    expect(tx.update).not.toHaveBeenCalled();
    expect(getHexInfos).not.toHaveBeenCalled();
  });
});
