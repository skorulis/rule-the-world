import { readFileSync } from "node:fs";
import { describe, expect, it } from "vitest";
import { battleProbability, type BattleInputs } from "./battle";

const fixtures: (BattleInputs & { strength: number; expected: number })[] = JSON.parse(
  readFileSync(new URL("../../../data/battle-probability-fixtures.json", import.meta.url), "utf8"),
);

describe("Battle probability", () => {
  it.each(fixtures)("matches shared vector %#", ({ strength, expected, ...inputs }) => {
    expect(battleProbability(strength, inputs)).toBe(expected);
  });

  it("improves with strength and attacker neighbors, and falls with gap and defender neighbors", () => {
    const inputs = { attackerScore: 2, defenderScore: 7, attackerNeighbors: 0, defenderNeighbors: 0 };
    const baseline = battleProbability(6, inputs);
    expect(battleProbability(15, inputs)).toBeGreaterThan(baseline);
    expect(battleProbability(40, inputs)).toBeGreaterThan(battleProbability(15, inputs));
    expect(battleProbability(6, { ...inputs, attackerNeighbors: 1 })).toBeGreaterThan(baseline);
    expect(battleProbability(6, { ...inputs, defenderNeighbors: 1 })).toBeLessThan(baseline);
    expect(battleProbability(6, { ...inputs, defenderScore: 8 })).toBeLessThan(baseline);
  });

  it.each([
    { attackerScore: -1 }, { defenderScore: Infinity }, { attackerNeighbors: 7 },
    { attackerNeighbors: 4, defenderNeighbors: 3 }, { defenderNeighbors: 0.5 },
  ])("rejects invalid input %j", (invalid) => {
    expect(() => battleProbability(6, { attackerScore: 0, defenderScore: 1,
      attackerNeighbors: 0, defenderNeighbors: 0, ...invalid })).toThrow("Invalid Battle inputs");
  });
});
