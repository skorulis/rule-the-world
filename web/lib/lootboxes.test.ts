import { describe, expect, it } from "vitest";
import { lootBoxDefinition, lootBoxDefinitions, parseLootBoxDefinitions, rollRarity } from "./lootboxes";

describe("lootboxes.json", () => {
  it("loads definitions with unique ids and valid rarities", () => {
    expect(lootBoxDefinitions.length).toBeGreaterThan(0);
    const ids = new Set(lootBoxDefinitions.map((def) => def.id));
    expect(ids.size).toBe(lootBoxDefinitions.length);
    for (const def of lootBoxDefinitions) {
      expect(def.name.trim()).not.toBe("");
      expect(def.cost).toBeGreaterThan(0);
      expect(lootBoxDefinition(def.id)).toEqual(def);
    }
  });
});

describe("parseLootBoxDefinitions", () => {
  const valid = {
    id: 1, name: "Box", cost: 10, rarity: "common",
    rewardCount: 2, odds: { common: 0.6, rare: 0.4 },
  };

  it("parses valid definitions", () => {
    expect(parseLootBoxDefinitions([valid])).toEqual([valid]);
  });

  it("rejects non-arrays and invalid entries", () => {
    expect(() => parseLootBoxDefinitions({})).toThrow("must be an array");
    for (const bad of [
      { ...valid, id: 0 },
      { ...valid, id: 1.5 },
      { ...valid, name: "" },
      { ...valid, cost: 0 },
      { ...valid, cost: -5 },
      { ...valid, rarity: "mythical" },
      { ...valid, rewardCount: 0 },
      { ...valid, rewardCount: 1.5 },
      { ...valid, odds: {} },
      { ...valid, odds: { mythical: 1 } },
      { ...valid, odds: { common: 0 } },
      { ...valid, odds: { common: -0.5, rare: 1.5 } },
      { ...valid, odds: { common: 1.5, rare: -0.5 } },
      { ...valid, odds: { common: 0.5, rare: 0.4 } },
      { ...valid, odds: "common" },
      { id: 2 },
    ]) {
      expect(() => parseLootBoxDefinitions([bad])).toThrow("Invalid loot box definition");
    }
  });

  it("rejects duplicate ids", () => {
    expect(() => parseLootBoxDefinitions([valid, { ...valid, name: "Other" }]))
      .toThrow("Duplicate loot box id: 1");
  });
});

describe("rollRarity", () => {
  const odds = { common: 0.5, rare: 0.3, epic: 0.2 };

  it("picks the rarity band containing the roll", () => {
    expect(rollRarity(odds, () => 0)).toBe("common");
    expect(rollRarity(odds, () => 0.49)).toBe("common");
    expect(rollRarity(odds, () => 0.5)).toBe("rare");
    expect(rollRarity(odds, () => 0.79)).toBe("rare");
    expect(rollRarity(odds, () => 0.8)).toBe("epic");
    expect(rollRarity(odds, () => 0.9999)).toBe("epic");
  });

  it("skips rarities with no odds", () => {
    expect(rollRarity({ rare: 1 }, () => 0)).toBe("rare");
  });
});
