import { describe, expect, it, vi } from "vitest";
import { dailyActivity, recordQuestActivity, type QuestTransaction } from "./progress";
import { questActivity } from "@/db/schema";

const now = new Date("2026-11-30T12:00:00Z");
const visit = (cell: bigint, timestamp = now.toISOString()) => ({ cell, timestamp: new Date(timestamp) });

describe("quest tile activity", () => {
  it("counts distinct current-day tiles, independently of repeat visits", () => {
    expect(dailyActivity([visit(BigInt(1)), visit(BigInt(1)), visit(BigInt(2))], new Set([BigInt(1)]), now)).toEqual([
      { cell: BigInt(1), day: "2026-11-30", isNew: true },
      { cell: BigInt(2), day: "2026-11-30", isNew: false },
    ]);
  });

  it("ignores old/future activity and uses earliest activity in mixed-day batches for newness", () => {
    expect(dailyActivity([
      visit(BigInt(1)), visit(BigInt(1), "2026-11-29T23:59:59Z"),
      visit(BigInt(2), "2026-11-30T12:00:01Z"), visit(BigInt(3), "2026-11-29T23:59:59Z"),
    ], new Set([BigInt(1), BigInt(2), BigInt(3)]), now)).toEqual([{ cell: BigInt(1), day: "2026-11-30", isNew: false }]);
  });

  it("uses UTC even when the submitted timestamp has an offset", () => {
    expect(dailyActivity([visit(BigInt(1), "2026-12-01T00:00:00+13:00")], new Set([BigInt(1)]), now))
      .toEqual([{ cell: BigInt(1), day: "2026-11-30", isNew: true }]);
  });

  it("never overwrites newness on upload retries or power-up/visit overlap", async () => {
    const conflict = vi.fn();
    const values = vi.fn(() => ({ onConflictDoNothing: conflict }));
    const tx = { insert: vi.fn(() => ({ values })) };
    await recordQuestActivity(tx as unknown as QuestTransaction, "u1", [visit(BigInt(1))], new Set(), now);
    expect(tx.insert).toHaveBeenCalledWith(questActivity);
    expect(values).toHaveBeenCalledWith([{ userId: "u1", cell: BigInt(1), day: "2026-11-30", isNew: false }]);
    expect(conflict).toHaveBeenCalledOnce();
  });

  it("does not write empty activity", async () => {
    const tx = { insert: vi.fn() };
    await recordQuestActivity(tx as unknown as QuestTransaction, "u1", [], new Set(), now);
    expect(tx.insert).not.toHaveBeenCalled();
  });
});
