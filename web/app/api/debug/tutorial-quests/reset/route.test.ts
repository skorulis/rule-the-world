import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { PgDialect } from "drizzle-orm/pg-core";
import type { SQL } from "drizzle-orm";

vi.mock("@/lib/auth", () => ({ auth: { api: { getSession: vi.fn() } } }));
vi.mock("@/lib/db", () => ({ db: { transaction: vi.fn() } }));

import { auth } from "@/lib/auth";
import { db } from "@/lib/db";
import { tutorialQuestClaim } from "@/db/schema";
import { POST } from "./route";

const request = () => new Request("http://test/api/debug/tutorial-quests/reset", {
  method: "POST", body: JSON.stringify({ userId: "other" }),
});
const lock = vi.fn();
const remove = vi.fn();
const deleteWhere = vi.fn();

beforeEach(() => {
  vi.resetAllMocks();
  vi.stubEnv("NODE_ENV", "development");
  vi.mocked(auth.api.getSession).mockResolvedValue({ user: { id: "u1" }, session: {} } as never);
  lock.mockResolvedValue([{ id: "u1" }]);
  remove.mockReturnValue({ where: deleteWhere });
  vi.mocked(db.transaction).mockImplementation(async (callback) => callback({
    select: () => ({ from: () => ({ where: () => ({ for: lock }) }) }), delete: remove,
  } as never));
});
afterEach(() => vi.unstubAllEnvs());

describe("debug tutorial reset", () => {
  it.each(["production", "test", ""])("fails closed in %s, even for an authenticated debug client", async (env) => {
    vi.stubEnv("NODE_ENV", env);
    expect((await POST(request())).status).toBe(404);
    expect(auth.api.getSession).not.toHaveBeenCalled();
    expect(db.transaction).not.toHaveBeenCalled();
  });

  it("requires authentication", async () => {
    vi.mocked(auth.api.getSession).mockResolvedValue(null);
    expect((await POST(request())).status).toBe(401);
    expect(db.transaction).not.toHaveBeenCalled();
  });

  it("locks the player and deletes only their tutorial claims", async () => {
    const response = await POST(request());
    expect(response.status).toBe(200);
    expect(response.headers.get("cache-control")).toBe("private, no-store");
    expect(await response.json()).toEqual({ reset: true });
    expect(lock).toHaveBeenCalledWith("update");
    expect(remove).toHaveBeenCalledExactlyOnceWith(tutorialQuestClaim);
    const predicate = deleteWhere.mock.calls[0][0] as SQL;
    const query = new PgDialect().sqlToQuery(predicate);
    expect(query.params).toEqual(["u1"]);
    expect(query.sql).toContain('"tutorial_quest_claim"."user_id" =');
  });

  it("does not delete anything for a missing player", async () => {
    lock.mockResolvedValue([]);
    expect((await POST(request())).status).toBe(404);
    expect(remove).not.toHaveBeenCalled();
  });

  it("sanitizes database failures", async () => {
    const logger = vi.spyOn(console, "error").mockImplementation(() => {});
    vi.mocked(db.transaction).mockRejectedValueOnce(new Error("private SQL"));
    try {
      const response = await POST(request());
      expect(response.status).toBe(500);
      expect(await response.json()).toEqual({ error: "Unable to reset tutorial quests" });
    } finally {
      logger.mockRestore();
    }
  });
});
