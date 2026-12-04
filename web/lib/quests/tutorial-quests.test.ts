import { beforeEach, describe, expect, it, vi } from "vitest";
import { PgDialect } from "drizzle-orm/pg-core";
import type { SQL } from "drizzle-orm";

vi.mock("@/lib/db", () => ({ db: { transaction: vi.fn() } }));
vi.mock("./tutorial-catalog", () => ({ tutorialDefinitions: [
  { id: 1, message: "First", icon: "map", goal: { type: "visit_tiles", target: 5 }, reward: { type: "unlock_daily_rewards", amount: 0 } },
  { id: 2, message: "Next", icon: "gift", goal: { type: "claim_stipend", target: 1 }, reward: { type: "coins", amount: 50 } },
  { id: 3, message: "Box", icon: "shippingbox", goal: { type: "purchase_box", target: 1 },
    reward: { type: "unlock_maneuvers", amount: 0 } },
] }));

import { user } from "@/db/auth-schema";
import { hexVisit, tutorialQuestClaim } from "@/db/schema";
import { db } from "@/lib/db";
import { claimTutorialQuest, getTutorialQuests } from "./tutorial-quests";

const dialect = new PgDialect();
const query = (value: SQL) => dialect.sqlToQuery(value);

function harness(count = 5, playerExists = true, stipendCollected = true, boxesPurchased = 0) {
  const claims: typeof tutorialQuestClaim.$inferSelect[] = [];
  const predicates: ReturnType<typeof query>[] = [];
  let coins = 10;
  let totalEarnings = 20;
  const lock = vi.fn(async () => playerExists ? [{ id: "u1", coins, totalEarnings }] : []);
  const tx = {
    select: vi.fn(() => ({ from: (table: unknown) => ({ where: (predicate: SQL) => {
      const compiled = query(predicate);
      predicates.push(compiled);
      if (table === user) return Object.assign(Promise.resolve([{
        stipendDay: stipendCollected ? "2026-01-01" : null, boxesPurchased,
      }]), { for: lock });
      if (table === hexVisit) return Promise.resolve([{ count }]);
      if (table === tutorialQuestClaim) return Promise.resolve(claims.filter((claim) =>
        claim.userId === compiled.params[0] && (compiled.params.length === 1 || claim.questId === compiled.params[1])));
      throw new Error("Unexpected select");
    } }) })),
    insert: vi.fn(() => ({ values: async (claim: typeof tutorialQuestClaim.$inferSelect) => { claims.push(claim); } })),
    update: vi.fn(() => ({ set: (values: { coins: SQL; totalEarnings: SQL }) => ({ where: () => ({ returning: async () => {
      coins += Number(query(values.coins).params[0]);
      totalEarnings += Number(query(values.totalEarnings).params[0]);
      return [{ coins, totalEarnings }];
    } }) }) })),
  };
  let tail = Promise.resolve();
  vi.mocked(db.transaction).mockImplementation((callback) => {
    const result = tail.then(() => callback(tx as never));
    tail = result.then(() => undefined, () => undefined);
    return result as never;
  });
  return { claims, predicates, lock, tx };
}

beforeEach(() => vi.resetAllMocks());

describe("tutorial quests", () => {
  it("returns one quest with bounded lifetime physical progress scoped to this account", async () => {
    const mock = harness(100);
    expect(await getTutorialQuests("u1")).toMatchObject({ activeQuest: { id: 1, progress: 5, completed: true }, dailyRewardsUnlocked: false });
    expect(mock.lock).toHaveBeenCalledWith("update");
    expect(mock.predicates.some(({ sql, params }) => sql.includes('"hex_visit"."total" >') && params[0] === "u1" && params[1] === 0)).toBe(true);
  });

  it("keeps incomplete quests and rejects premature, unknown and out-of-order claims", async () => {
    const mock = harness(2);
    expect(await getTutorialQuests("u1")).toMatchObject({ activeQuest: { progress: 2, completed: false } });
    await expect(claimTutorialQuest("u1", 1)).rejects.toMatchObject({ status: 409 });
    await expect(claimTutorialQuest("u1", 2)).rejects.toMatchObject({ status: 409 });
    await expect(claimTutorialQuest("u1", 999)).rejects.toMatchObject({ status: 404 });
    expect(mock.claims).toHaveLength(0);
  });

  it("credits once across concurrent retries and reveals the next numeric ID", async () => {
    const mock = harness(8);
    const [first, retry] = await Promise.all([claimTutorialQuest("u1", 1), claimTutorialQuest("u1", 1)]);
    expect(first).toMatchObject({ credited: 0, coins: 10, totalEarnings: 20, activeQuest: { id: 2 }, dailyRewardsUnlocked: true });
    expect(retry).toMatchObject({ credited: 0, coins: 10, totalEarnings: 20, activeQuest: { id: 2 }, dailyRewardsUnlocked: true });
    expect(mock.claims).toHaveLength(1);
    expect(mock.claims[0].coinReward).toBe(0);
    expect(mock.tx.update).toHaveBeenCalledTimes(1);
    const [bonus, bonusRetry] = await Promise.all([claimTutorialQuest("u1", 2), claimTutorialQuest("u1", 2)]);
    expect(bonus).toMatchObject({ credited: 50, coins: 60, totalEarnings: 70, activeQuest: { id: 3 } });
    expect(bonusRetry).toMatchObject({ credited: 0, coins: 60, totalEarnings: 70 });
    expect(await getTutorialQuests("u1")).toMatchObject({ activeQuest: { id: 3 }, dailyRewardsUnlocked: true });
    expect(await getTutorialQuests("u2")).toMatchObject({ activeQuest: { id: 1 }, dailyRewardsUnlocked: false });
  });

  it("requires a collected stipend but accepts historical collections", async () => {
    harness(5, true, false);
    await claimTutorialQuest("u1", 1);
    expect(await getTutorialQuests("u1")).toMatchObject({ activeQuest: { id: 2, progress: 0, completed: false } });
    await expect(claimTutorialQuest("u1", 2)).rejects.toMatchObject({ status: 409 });
    const mock = harness(5);
    mock.claims.push({ userId: "u1", questId: 1, claimedAt: new Date(), coinReward: 15 });
    expect(await getTutorialQuests("u1")).toMatchObject({ activeQuest: { id: 2, progress: 1, completed: true }, dailyRewardsUnlocked: true });
  });

  it("tracks reward box purchases for the shop tutorial quest", async () => {
    const priorClaims = () => ([
      { userId: "u1", questId: 1, claimedAt: new Date(), coinReward: 0 },
      { userId: "u1", questId: 2, claimedAt: new Date(), coinReward: 30 },
    ] as typeof tutorialQuestClaim.$inferSelect[]);
    const unpurchased = harness(5, true, true, 0);
    unpurchased.claims.push(...priorClaims());
    expect(await getTutorialQuests("u1"))
      .toMatchObject({ activeQuest: { id: 3, progress: 0, completed: false }, dailyRewardsUnlocked: true });
    const purchased = harness(5, true, true, 2);
    purchased.claims.push(...priorClaims());
    expect(await getTutorialQuests("u1")).toMatchObject({ activeQuest: { id: 3, progress: 1, completed: true },
      dailyRewardsUnlocked: true, unlockedFeatures: ["daily_rewards"] });
    expect((await claimTutorialQuest("u1", 3)).unlockedFeatures).toContain("maneuvers");
  });

  it("rejects missing players", async () => {
    harness(5, false);
    await expect(getTutorialQuests("missing")).rejects.toMatchObject({ status: 404 });
    await expect(claimTutorialQuest("missing", 2)).rejects.toMatchObject({ status: 404 });
  });
});
