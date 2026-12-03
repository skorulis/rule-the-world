import type { SQL } from "drizzle-orm";
import { PgDialect } from "drizzle-orm/pg-core";
import { beforeEach, describe, expect, it, vi } from "vitest";

vi.mock("@/lib/db", () => ({ db: {} }));
vi.mock("./battle-context", () => ({ loadBattleContext: vi.fn() }));
vi.mock("@/lib/quests/progress", () => ({ recordQuestActivity: vi.fn() }));

import { loadBattleContext } from "./battle-context";
import { resolveBattle } from "./resolve-battle";
import { recordQuestActivity } from "@/lib/quests/progress";

const cell = BigInt("0x8a2830828767fff");
const client = { probabilityBasisPoints: 1, formulaVersion: 1 };
const query = (value: SQL) => new PgDialect().sqlToQuery(value);

function transaction(known = false, finalScore = "1") {
  const updateWhere = vi.fn().mockResolvedValue([]);
  const set = vi.fn().mockReturnValue({ where: updateWhere });
  const upsert = vi.fn().mockResolvedValue([]);
  const values = vi.fn().mockReturnValue({ onConflictDoUpdate: upsert });
  const tx = {
    execute: vi.fn().mockResolvedValue([{ attacker_score: finalScore }]),
    select: vi.fn().mockReturnValue({ from: () => ({ where: vi.fn().mockResolvedValue(known ? [{ cell }] : []) }) }),
    insert: vi.fn().mockReturnValue({ values }),
    update: vi.fn().mockReturnValue({ set }),
  };
  return { tx, set, values, upsert, updateWhere };
}

beforeEach(() => {
  vi.clearAllMocks();
  vi.mocked(loadBattleContext).mockResolvedValue({
    defenderIds: ["d1", "d2"], context: { cell: cell.toString(16), eligible: true, formulaVersion: 1,
      attackerScore: 0, defenderScore: 1, attackerNeighbors: 0, defenderNeighbors: 0 },
  });
});

describe("Battle resolution", () => {
  it("uses server probability rather than the submitted chance and reduces every tied defender", async () => {
    const { tx, values, set, updateWhere } = transaction();
    const result = await resolveBattle(tx as never, "attacker", cell, 6, client, () => 8570);
    expect(result).toMatchObject({ outcome: "success", probabilityBasisPoints: 8571 });
    expect(values).toHaveBeenCalledWith({ userId: "attacker", cell, lastVisit: new Date(0), score: "1" });
    const update = set.mock.calls[0][0];
    expect(query(update.score).params).toEqual(["1"]);
    expect(query(update.battlePenalty).sql).toContain('"hex_visit"."battle_penalty" + "hex_visit"."score"');
    expect(query(updateWhere.mock.calls[0][0]).params).toEqual(expect.arrayContaining(["d1", "d2"]));
    expect(recordQuestActivity).toHaveBeenCalledWith(tx, "attacker", [{ cell, timestamp: expect.any(Date) }], new Set([cell]), expect.any(Date));
  });

  it("keeps success score arithmetic in PostgreSQL numeric and considers every non-defender rival", async () => {
    const { tx, values, set } = transaction(true, "9.75");
    await resolveBattle(tx as never, "attacker", cell, 6, client, () => 0);
    const scoreQuery = query(tx.execute.mock.calls[0][0]);
    expect(scoreQuery.sql).toContain("greatest(1::numeric");
    expect(scoreQuery.sql).toContain("not in");
    expect(scoreQuery.params).toContain("d1");
    expect(scoreQuery.params).toContain("d2");
    expect(values.mock.calls[0][0].score).toBe("9.75");
    expect(query(set.mock.calls[0][0].score).sql).toContain("::numeric - 1");
    expect(recordQuestActivity).toHaveBeenCalledWith(tx, "attacker", expect.anything(), new Set(), expect.any(Date));
  });

  it("loses at the exact roll boundary without changing scores or quest activity", async () => {
    const { tx } = transaction();
    expect(await resolveBattle(tx as never, "attacker", cell, 6, client, () => 8571)).toMatchObject({ outcome: "failure" });
    expect(tx.insert).not.toHaveBeenCalled();
    expect(tx.update).not.toHaveBeenCalled();
    expect(recordQuestActivity).not.toHaveBeenCalled();
  });

  it("never rolls or writes for a stale ineligible target", async () => {
    vi.mocked(loadBattleContext).mockResolvedValueOnce({ defenderIds: [], context: {
      cell: cell.toString(16), eligible: false, formulaVersion: 1,
      attackerScore: 2, defenderScore: 2, attackerNeighbors: 0, defenderNeighbors: 0,
    } });
    const { tx } = transaction();
    const roll = vi.fn();
    expect(await resolveBattle(tx as never, "attacker", cell, 6, client, roll)).toBeNull();
    expect(roll).not.toHaveBeenCalled();
    expect(tx.insert).not.toHaveBeenCalled();
  });
});
