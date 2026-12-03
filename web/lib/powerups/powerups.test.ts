import { describe, expect, it } from "vitest";
import { rarities } from "../rarity";
import {
  powerUpDefinition,
  powerUpDefinitions,
  powerUpTypes,
  randomPowerUp,
} from "./powerups";

describe("powerup definitions", () => {
  it("loads definitions with unique positive ids", () => {
    expect(powerUpDefinitions.length).toBeGreaterThan(0);
    const ids = powerUpDefinitions.map((def) => def.id);
    expect(new Set(ids).size).toBe(ids.length);
    for (const def of powerUpDefinitions) {
      expect(def.id).toBeGreaterThan(0);
      expect(powerUpTypes).toContain(def.type);
      expect(rarities).toContain(def.rarity);
      expect(Number.isInteger(def.bonus)).toBe(true);
      expect(def.squares).toBeGreaterThan(0);
      expect(def.description.trim()).not.toBe("");
      if (def.type === "attack") {
        expect(def.battleStrength).toBeGreaterThan(0);
        expect(def.squares).toBe(1);
        expect(def.bonus).toBe(0);
      } else {
        expect(def.description).toContain("{bonus}");
        expect(def.description).toContain("{squares}");
      }
    }
  });

  it("defines each type at common, rare, and epic", () => {
    for (const type of powerUpTypes) {
      for (const rarity of ["common", "rare", "epic"]) {
        expect(powerUpDefinitions.filter((def) => def.type === type && def.rarity === rarity)).toHaveLength(1);
      }
    }
  });

  it("common adds +1 to 3 tiles, rare +2 to 5, and epic +3 to 7", () => {
    const stats = {
      common: { bonus: 1, squares: 3 },
      rare: { bonus: 2, squares: 5 },
      epic: { bonus: 3, squares: 7 },
    };
    for (const rarity of ["common", "rare", "epic"] as const) {
      for (const def of powerUpDefinitions.filter((def) => def.rarity === rarity && def.type !== "attack")) {
        expect(def).toMatchObject(stats[rarity]);
      }
    }
  });

  it("looks up epic variants without changing existing ids", () => {
    expect(powerUpDefinition(7)).toMatchObject({ type: "infiltrate", rarity: "epic" });
    expect(powerUpDefinition(8)).toMatchObject({ type: "defend", rarity: "epic" });
    expect(powerUpDefinition(9)).toMatchObject({ type: "explore", rarity: "epic" });
  });

  it("randomPowerUp can select each epic variant", () => {
    for (const [index, id] of [7, 8, 9, 12].entries()) {
      expect(randomPowerUp(() => index / 4, "epic")).toBe(powerUpDefinition(id));
    }
  });

  it("includes Common and Rare Infiltrate", () => {
    expect(powerUpDefinition(1)).toMatchObject({ type: "infiltrate", rarity: "common", bonus: 1, squares: 3 });
    expect(powerUpDefinition(2)).toMatchObject({ type: "infiltrate", rarity: "rare", bonus: 2, squares: 5 });
  });

  it("separates Infiltrate score boosts from Attack capture attempts", () => {
    expect(powerUpTypes).toEqual(["infiltrate", "defend", "explore", "attack"]);
    for (const id of [1, 2, 7]) {
      expect(powerUpDefinition(id)?.type).toBe("infiltrate");
      expect(powerUpDefinition(id)?.bonus).toBeGreaterThan(0);
      expect(powerUpDefinition(id)?.battleStrength).toBeUndefined();
    }
    for (const [index, id] of [10, 11, 12].entries()) {
      expect(powerUpDefinition(id)).toMatchObject({
        type: "attack", bonus: 0, squares: 1, battleStrength: [6, 15, 40][index],
      });
    }
  });

  it("looks up definitions by id", () => {
    const first = powerUpDefinitions[0];
    expect(powerUpDefinition(first.id)).toEqual(first);
    expect(powerUpDefinition(-1)).toBeUndefined();
  });

  it("randomPowerUp picks uniformly from the definitions", () => {
    expect(randomPowerUp(() => 0)).toBe(powerUpDefinitions[0]);
    expect(randomPowerUp(() => 0.999)).toBe(powerUpDefinitions[powerUpDefinitions.length - 1]);
  });

  it("randomPowerUp can be limited to a single rarity", () => {
    const commons = powerUpDefinitions.filter((def) => def.rarity === "common");
    expect(commons.length).toBeGreaterThan(0);
    expect(randomPowerUp(() => 0, "common")).toBe(commons[0]);
    expect(randomPowerUp(() => 0.999, "common")).toBe(commons[commons.length - 1]);
    for (let step = 0; step < 20; step++) {
      expect(randomPowerUp(() => step / 20, "common").rarity).toBe("common");
    }
  });
});
