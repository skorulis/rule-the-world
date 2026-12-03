import { getPentagons } from "h3-js";
import { describe, expect, it, vi } from "vitest";

vi.mock("@/lib/db", () => ({ db: {} }));

import { battleCells, loadBattleContext } from "./battle-context";

const cell = BigInt("0x8a2830828767fff");
const neighbors = battleCells(cell).filter((value) => value !== cell);
const row = (cell: bigint, user_id: string, score: string, position = 1) => ({ cell: cell.toString(), user_id, score, position });

function context(rows: ReturnType<typeof row>[]) {
  return loadBattleContext("attacker", cell, { execute: vi.fn().mockResolvedValue(rows) } as never);
}

describe("Battle context", () => {
  it("attacks all rival leaders and counts only outright neighbor ownership", async () => {
    const result = await context([
      row(cell, "defender1", "10"), row(cell, "defender2", "10"), row(cell, "attacker", "1", 3),
      row(neighbors[0], "attacker", "1"), row(neighbors[1], "defender1", "1"),
      row(neighbors[2], "defender2", "1"), row(neighbors[3], "third", "1"),
      row(neighbors[4], "attacker", "1"), row(neighbors[4], "defender1", "1"),
      row(neighbors[5], "attacker", "0"),
    ]);
    expect(result.defenderIds).toEqual(["defender1", "defender2"]);
    expect(result.context).toMatchObject({ cell: cell.toString(16), eligible: true,
      attackerScore: 1, defenderScore: 10, attackerNeighbors: 1, defenderNeighbors: 2 });
  });

  it("allows an attacker tied at the top without making them a defender", async () => {
    expect((await context([row(cell, "attacker", "1"), row(cell, "defender", "1")])).defenderIds).toEqual(["defender"]);
  });

  it("allows never-visited attackers and fractional scores", async () => {
    expect((await context([row(cell, "defender", "0.25")])).context).toMatchObject({ eligible: true, attackerScore: 0, defenderScore: 0.25 });
  });

  it("rejects empty, zero-score and outright self-owned targets", async () => {
    for (const rows of [[], [row(cell, "defender", "0")], [row(cell, "attacker", "2"), row(cell, "defender", "1", 2)]]) {
      expect((await context(rows)).context.eligible).toBe(false);
    }
  });

  it("does not assume six neighbors around a pentagon", () => {
    const pentagon = BigInt(`0x${getPentagons(10)[0]}`);
    expect(battleCells(pentagon).filter((value) => value !== pentagon)).toHaveLength(5);
  });
});
