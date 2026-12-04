import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { PgDialect } from "drizzle-orm/pg-core";
import type { SQL } from "drizzle-orm";

vi.mock("@/lib/db", () => ({ db: { transaction: vi.fn() } }));

import { user } from "@/db/auth-schema";
import { dailyQuest, questActivity, questClaim } from "@/db/schema";
import { db } from "@/lib/db";
import { claimQuest, getToday } from "./daily-quests";

const day = "2026-11-30";
const dialect = new PgDialect();
const params = (value: SQL) => dialect.sqlToQuery(value).params;

function harness(total = 30, newTiles = 15, dailyRewardsUnlocked = true) {
  const definitions = new Map<string, typeof dailyQuest.$inferSelect>();
  const claims: typeof questClaim.$inferSelect[] = [];
  let coins = 10;
  let earnings = 20;
  const lock = vi.fn(async () => [{ id: "u1", coins, totalEarnings: earnings, dailyRewardsUnlocked }]);
  const predicates: unknown[][] = [];
  const tx = {
    select: vi.fn(() => ({ from: (table: unknown) => ({ where: (predicate: SQL) => {
      predicates.push(params(predicate));
      if (table === user) return { for: lock };
      if (table === dailyQuest) return Promise.resolve([...definitions.values()].filter((row) => row.day === params(predicate)[0]));
      if (table === questActivity) return Promise.resolve([{ total, newTiles }]);
      if (table === questClaim) return Promise.resolve(claims.filter((row) => row.day === params(predicate)[1]));
      throw new Error("Unexpected select");
    } }) })),
    insert: vi.fn((table: unknown) => ({ values: (values: unknown) => {
      if (table === dailyQuest) return { onConflictDoNothing: async () => {
        for (const row of values as typeof dailyQuest.$inferSelect[]) {
          const key = `${row.day}/${row.rarity}`;
          if (!definitions.has(key)) definitions.set(key, row);
        }
      } };
      if (table === questClaim) {
        claims.push(values as typeof questClaim.$inferSelect);
        return Promise.resolve();
      }
      throw new Error("Unexpected insert");
    } })),
    update: vi.fn(() => ({ set: (set: { coins: SQL; totalEarnings: SQL }) => ({ where: () => ({ returning: async () => {
      coins += Number(params(set.coins)[0]);
      earnings += Number(params(set.totalEarnings)[0]);
      return [{ coins, totalEarnings: earnings }];
    } }) }) })),
  };
  let tail = Promise.resolve();
  vi.mocked(db.transaction).mockImplementation((callback) => {
    const result = tail.then(() => callback(tx as never));
    tail = result.then(() => undefined, () => undefined);
    return result as never;
  });
  return { definitions, claims, lock, tx, predicates };
}

beforeEach(() => {
  vi.resetAllMocks();
  vi.useFakeTimers({ toFake: ["Date"] });
  vi.setSystemTime(new Date(`${day}T12:00:00Z`));
  vi.spyOn(Math, "random").mockReturnValue(0);
});
afterEach(() => { vi.useRealTimers(); vi.restoreAllMocks(); });

describe("daily quests and claims", () => {
  it("requires the tutorial unlock before awarding daily quest coins", async () => {
    const mock = harness(30, 15, false);
    await expect(claimQuest("u1", day, `${day}/common`)).rejects.toMatchObject({ status: 403 });
    expect(mock.tx.update).not.toHaveBeenCalled();
  });

  it("persists three shared snapshots and returns bounded progress and UTC reset", async () => {
    const mock = harness();
    const first = await getToday("u1");
    vi.mocked(Math.random).mockReturnValue(0.99);
    const second = await getToday("u2");
    expect(second.quests).toEqual(first.quests);
    expect(mock.definitions.size).toBe(3);
    expect(first.resetsAt).toBe("2026-12-01T00:00:00.000Z");
    expect(first.quests.map((quest) => [quest.rarity, quest.progress, quest.completed, quest.claimed])).toEqual([
      ["common", 5, true, false], ["rare", 15, true, false], ["epic", 30, true, false],
    ]);
    expect(mock.lock).toHaveBeenCalledWith("update");
    expect(mock.predicates).toContainEqual(["u2", day]);
  });

  it("uses new-tile counts for exploration quests", async () => {
    harness(30, 2);
    vi.mocked(Math.random).mockReturnValue(0.99);
    const today = await getToday("u1");
    expect(today.quests.every((quest) => quest.type === "visit_new_tiles" && quest.progress === 2 && !quest.completed)).toBe(true);
  });

  it("credits coins and total earnings once, including concurrent retry requests", async () => {
    const mock = harness();
    const [first, retry] = await Promise.all([
      claimQuest("u1", day, `${day}/common`), claimQuest("u1", day, `${day}/common`),
    ]);
    expect(first).toMatchObject({ credited: 25, coins: 35, totalEarnings: 45 });
    expect(retry).toMatchObject({ credited: 0, coins: 35, totalEarnings: 45 });
    expect(first.today.quests[0].claimed).toBe(true);
    expect(mock.claims).toHaveLength(1);
    expect(mock.tx.update).toHaveBeenCalledOnce();
    expect(mock.tx.update).toHaveBeenCalledWith(user);
  });

  it("does not pay for incomplete, missing, or expired selections", async () => {
    const mock = harness(0, 0);
    await expect(claimQuest("u1", day, `${day}/common`)).rejects.toMatchObject({ status: 409 });
    await expect(claimQuest("u1", day, `${day}/missing`)).rejects.toMatchObject({ status: 404 });
    await expect(claimQuest("u1", "2026-11-29", "2026-11-29/common")).rejects.toMatchObject({ status: 409 });
    expect(mock.claims).toHaveLength(0);
    expect(mock.tx.update).not.toHaveBeenCalled();
  });

  it("starts a fresh selection at UTC rollover and rejects yesterday's claim", async () => {
    harness();
    await getToday("u1");
    vi.setSystemTime(new Date("2026-12-01T00:00:00Z"));
    const today = await getToday("u1");
    expect(today.day).toBe("2026-12-01");
    expect(today.quests.every((quest) => quest.id.startsWith("2026-12-01/"))).toBe(true);
    await expect(claimQuest("u1", day, `${day}/common`)).rejects.toMatchObject({ status: 409 });
  });

  it("checks the current day after waiting for the user lock", async () => {
    const mock = harness();
    mock.lock.mockImplementationOnce(async () => {
      vi.setSystemTime(new Date("2026-12-01T00:00:00Z"));
      return [{ id: "u1", coins: 10, totalEarnings: 20, dailyRewardsUnlocked: true }];
    });
    await expect(claimQuest("u1", day, `${day}/common`)).rejects.toMatchObject({ status: 409 });
    expect(mock.tx.update).not.toHaveBeenCalled();
  });
});
