import { describe, expect, it } from "vitest";
import { parseTutorialQuests, tutorialDefinitions } from "./tutorial-catalog";

const quest = { id: 1, message: "Visit tiles", icon: "figure.walk",
  goal: { type: "visit_tiles", target: 5 }, reward: { type: "coins", amount: 15 } };

describe("tutorial catalog", () => {
  it("ships the five-tile tutorial and sorts IDs numerically", () => {
    expect(tutorialDefinitions[0]).toMatchObject({ id: 1, goal: quest.goal, reward: { type: "unlock_daily_rewards", amount: 0 } });
    expect(tutorialDefinitions[1]).toMatchObject({ id: 2, goal: { type: "claim_stipend", target: 1 }, reward: { type: "coins", amount: 50 } });
    expect(tutorialDefinitions[2])
      .toMatchObject({ id: 3, goal: { type: "purchase_box", target: 1 }, reward: { type: "unlock_maneuvers", amount: 0 } });
    expect(parseTutorialQuests([{ ...quest, id: 10 }, { ...quest, id: 2 }]).map((q) => q.id)).toEqual([2, 10]);
    expect(parseTutorialQuests([{ ...quest, goal: { type: "purchase_box", target: 3 } }])).toHaveLength(1);
    expect(parseTutorialQuests([])).toEqual([]);
  });

  it.each([
    null, {}, [null], [quest, quest], [{ ...quest, id: 0 }], [{ ...quest, id: 1.5 }],
    [{ ...quest, id: 2_147_483_648 }], [{ ...quest, message: " " }], [{ ...quest, icon: "" }],
    [{ ...quest, goal: { type: "unknown", target: 5 } }], [{ ...quest, goal: { type: "visit_tiles", target: -1 } }],
    [{ ...quest, reward: { type: "coins", amount: 0 } }], [{ ...quest, reward: { type: "items", amount: 1 } }],
  ].map((raw) => ({ raw })))("rejects malformed definitions: $raw", ({ raw }) => {
    expect(() => parseTutorialQuests(raw)).toThrow();
  });
});
