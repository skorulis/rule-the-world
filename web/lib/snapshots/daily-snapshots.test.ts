import { beforeEach, describe, expect, it, vi } from "vitest";

const { execute, insertValues, onConflictDoNothing, selectWhere, updateWhere } = vi.hoisted(() => ({
  execute: vi.fn(),
  insertValues: vi.fn(),
  onConflictDoNothing: vi.fn(),
  selectWhere: vi.fn(),
  updateWhere: vi.fn(),
}));

vi.mock("@/lib/db", () => ({
  db: {
    transaction: vi.fn((callback: (tx: unknown) => unknown) =>
      callback({
        execute,
        insert: () => ({ values: insertValues }),
      })),
    select: () => ({ from: () => ({ where: selectWhere }) }),
    update: () => ({ set: () => ({ where: updateWhere }) }),
  },
}));

import { buildRecapMessage, snapshotDay } from "./daily-snapshots";

const sender = { send: vi.fn(), close: vi.fn() };
const now = new Date("2026-12-02T00:10:00Z");

beforeEach(() => {
  vi.clearAllMocks();
  insertValues.mockReturnValue({ onConflictDoNothing });
  selectWhere.mockResolvedValue([{ token: "dev-token", environment: "development" }]);
  updateWhere.mockResolvedValue(undefined);
  sender.send.mockResolvedValue("sent");
  // lock, totals, previous day, existing day
  execute.mockResolvedValue([]);
});

describe("buildRecapMessage", () => {
  it("describes new tiles and ownership gains", () => {
    expect(buildRecapMessage(4, 3)).toBe("Yesterday you visited 4 new tiles and gained ownership of 3 tiles.");
  });

  it("singularizes tile", () => {
    expect(buildRecapMessage(1, 1)).toBe("Yesterday you visited 1 new tile and gained ownership of 1 tile.");
  });

  it("mentions lost ownership", () => {
    expect(buildRecapMessage(2, -1)).toBe("Yesterday you visited 2 new tiles and lost ownership of 1 tile.");
    expect(buildRecapMessage(0, -3)).toBe("Yesterday you lost ownership of 3 tiles.");
  });

  it("returns null when nothing changed", () => {
    expect(buildRecapMessage(0, 0)).toBeNull();
  });
});

describe("snapshotDay", () => {
  it("creates baseline snapshots without notifying new users", async () => {
    execute
      .mockResolvedValueOnce([]) // lock
      .mockResolvedValueOnce([{ user_id: "a", visited: 10, owned: 5 }]) // totals
      .mockResolvedValueOnce([]) // previous day
      .mockResolvedValueOnce([]); // existing day

    const summary = await snapshotDay(now, sender);
    expect(summary).toMatchObject({ day: "2026-12-02", users: 1, snapshots: 1, notifications: 0 });
    expect(insertValues).toHaveBeenCalledWith([
      { userId: "a", day: "2026-12-02", visitedCount: 10, ownedCount: 5 },
    ]);
    expect(sender.send).not.toHaveBeenCalled();
  });

  it("sends a recap for changed users and marks them notified", async () => {
    execute
      .mockResolvedValueOnce([])
      .mockResolvedValueOnce([{ user_id: "a", visited: 14, owned: 8 }])
      .mockResolvedValueOnce([{ user_id: "a", visited_count: 10, owned_count: 5 }])
      .mockResolvedValueOnce([]);

    const summary = await snapshotDay(now, sender);
    expect(summary).toMatchObject({ notifications: 1, sent: 1 });
    expect(sender.send).toHaveBeenCalledWith(
      { token: "dev-token", environment: "development" },
      "Yesterday you visited 4 new tiles and gained ownership of 3 tiles.",
    );
    expect(updateWhere).toHaveBeenCalled();
  });

  it("skips users already snapshotted or notified for the day", async () => {
    execute
      .mockResolvedValueOnce([])
      .mockResolvedValueOnce([
        { user_id: "a", visited: 14, owned: 8 },
        { user_id: "b", visited: 9, owned: 3 },
      ])
      .mockResolvedValueOnce([
        { user_id: "a", visited_count: 10, owned_count: 5 },
        { user_id: "b", visited_count: 5, owned_count: 3 },
      ])
      .mockResolvedValueOnce([
        { user_id: "a", notified_at: null },
        { user_id: "b", notified_at: now },
      ]);

    const summary = await snapshotDay(now, sender);
    expect(summary).toMatchObject({ snapshots: 0, notifications: 1 });
    expect(sender.send).toHaveBeenCalledTimes(1);
    expect(sender.send).toHaveBeenCalledWith(
      expect.anything(),
      "Yesterday you visited 4 new tiles and gained ownership of 3 tiles.",
    );
  });

  it("does not notify when deltas are zero", async () => {
    execute
      .mockResolvedValueOnce([])
      .mockResolvedValueOnce([{ user_id: "a", visited: 10, owned: 5 }])
      .mockResolvedValueOnce([{ user_id: "a", visited_count: 10, owned_count: 5 }])
      .mockResolvedValueOnce([]);

    const summary = await snapshotDay(now, sender);
    expect(summary.notifications).toBe(0);
    expect(sender.send).not.toHaveBeenCalled();
    expect(updateWhere).not.toHaveBeenCalled();
  });

  it("leaves notified_at unset when every token send fails", async () => {
    execute
      .mockResolvedValueOnce([])
      .mockResolvedValueOnce([{ user_id: "a", visited: 4, owned: 2 }])
      .mockResolvedValueOnce([{ user_id: "a", visited_count: 0, owned_count: 0 }])
      .mockResolvedValueOnce([]);
    sender.send.mockResolvedValue("failed");

    const summary = await snapshotDay(now, sender);
    expect(summary).toMatchObject({ notifications: 1, failed: 1 });
    expect(updateWhere).not.toHaveBeenCalled();
  });
});
