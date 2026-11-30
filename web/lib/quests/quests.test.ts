import { describe, expect, it } from "vitest";
import { parseQuests, questDefinitions, questRarities, selectQuests } from "./quests";

describe("daily quest catalog", () => {
  it("has both types at each supported rarity", () => {
    expect(questDefinitions).toHaveLength(6);
    for (const rarity of questRarities) {
      expect(questDefinitions.filter((quest) => quest.rarity === rarity).map((quest) => quest.type).sort())
        .toEqual(["visit_new_tiles", "visit_tiles"]);
    }
  });

  it("selects exactly one definition per rarity", () => {
    for (const random of [0, 0.49, 0.99]) {
      const quests = selectQuests(() => random);
      expect(quests.map((quest) => quest.rarity)).toEqual(questRarities);
      expect(quests.every((quest) => questDefinitions.includes(quest))).toBe(true);
    }
  });

  it.each([null, {}, [], [null], [...questDefinitions, questDefinitions[0]],
    questDefinitions.map((quest) => ({ ...quest, value: 0 })),
    questDefinitions.map((quest) => ({ ...quest, coinReward: 1.5 })),
    questDefinitions.map((quest) => ({ ...quest, rarity: "legendary" })),
    questDefinitions.map((quest) => ({ ...quest, type: "unknown" }))].map((raw) => [raw]))("rejects invalid catalogs %#", (raw) => {
    expect(() => parseQuests(raw)).toThrow();
  });
});
