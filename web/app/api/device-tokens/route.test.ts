import { beforeEach, describe, expect, it, vi } from "vitest";
import { PgDialect } from "drizzle-orm/pg-core";

const insertChain = {
  values: vi.fn().mockReturnThis(),
  onConflictDoUpdate: vi.fn().mockResolvedValue(undefined),
};
const deleteChain = { where: vi.fn().mockResolvedValue(undefined) };

vi.mock("@/lib/auth", () => ({ auth: { api: { getSession: vi.fn() } } }));
vi.mock("@/lib/db", () => ({
  db: { execute: vi.fn(), insert: vi.fn(), delete: vi.fn() },
}));

import { auth } from "@/lib/auth";
import { db } from "@/lib/db";
import { DELETE, POST } from "./route";

const request = (method: string, body: unknown) =>
  new Request("http://test/api/device-tokens", { method, body: JSON.stringify(body) });

beforeEach(() => {
  vi.resetAllMocks();
  insertChain.values.mockReturnThis();
  insertChain.onConflictDoUpdate.mockResolvedValue(undefined);
  deleteChain.where.mockResolvedValue(undefined);
  vi.mocked(auth.api.getSession).mockResolvedValue({ user: { id: "u1" }, session: {} } as never);
  vi.mocked(db.execute).mockResolvedValue([] as never);
  vi.mocked(db.insert).mockReturnValue(insertChain as never);
  vi.mocked(db.delete).mockReturnValue(deleteChain as never);
});

describe("POST /api/device-tokens", () => {
  it("requires authentication", async () => {
    vi.mocked(auth.api.getSession).mockResolvedValueOnce(null);
    expect((await POST(request("POST", { token: "abc" }))).status).toBe(401);
    expect(db.insert).not.toHaveBeenCalled();
  });

  it("upserts the token for the session user", async () => {
    const response = await POST(request("POST", { token: "deadbeef", environment: "production" }));
    expect(response.status).toBe(200);
    expect(await response.json()).toEqual({ registered: true });
    expect(response.headers.get("cache-control")).toBe("private, no-store");
    expect(insertChain.values).toHaveBeenCalledWith({
      token: "deadbeef", userId: "u1", environment: "production",
    });
    expect(insertChain.onConflictDoUpdate).toHaveBeenCalled();
    const conflict = insertChain.onConflictDoUpdate.mock.calls[0][0] as { set: Record<string, unknown> };
    expect(conflict.set).toMatchObject({ userId: "u1", environment: "production" });
    expect(conflict.set).not.toHaveProperty("enabled");
    expect(conflict.set.lastSeenAt).toBeInstanceOf(Date);
  });

  it("applies an explicit enabled flag on insert and conflict", async () => {
    await POST(request("POST", { token: "deadbeef", enabled: false }));
    expect(insertChain.values).toHaveBeenCalledWith({
      token: "deadbeef", userId: "u1", environment: "development", enabled: false,
    });
    const conflict = insertChain.onConflictDoUpdate.mock.calls[0][0] as { set: Record<string, unknown> };
    expect(conflict.set.enabled).toBe(false);
  });

  it("defaults an unknown environment to development", async () => {
    await POST(request("POST", { token: "deadbeef", environment: "staging" }));
    expect(insertChain.values).toHaveBeenCalledWith({
      token: "deadbeef", userId: "u1", environment: "development",
    });
  });

  it("rejects invalid tokens", async () => {
    for (const token of [undefined, null, "", "   ", 42, "x".repeat(257)]) {
      const response = await POST(request("POST", { token }));
      expect(response.status).toBe(400);
    }
    expect(db.insert).not.toHaveBeenCalled();
  });

  it("rejects a malformed JSON body", async () => {
    const response = await POST(new Request("http://test/api/device-tokens", { method: "POST", body: "not json" }));
    expect(response.status).toBe(400);
  });

  it("sanitizes database failures", async () => {
    const logger = vi.spyOn(console, "error").mockImplementation(() => {});
    try {
      insertChain.onConflictDoUpdate.mockRejectedValueOnce(new Error("private SQL"));
      const response = await POST(request("POST", { token: "deadbeef" }));
      expect(response.status).toBe(500);
      expect(await response.json()).toEqual({ error: "Unable to register device token" });
    } finally {
      logger.mockRestore();
    }
  });
});

describe("DELETE /api/device-tokens", () => {
  it("requires authentication", async () => {
    vi.mocked(auth.api.getSession).mockResolvedValueOnce(null);
    expect((await DELETE(request("DELETE", { token: "abc" }))).status).toBe(401);
    expect(db.delete).not.toHaveBeenCalled();
  });

  it("deletes the token scoped to the session user", async () => {
    const response = await DELETE(request("DELETE", { token: "deadbeef" }));
    expect(response.status).toBe(200);
    expect(await response.json()).toEqual({ deleted: true });
    const where = deleteChain.where.mock.calls[0][0];
    const query = new PgDialect().sqlToQuery(where.getSQL());
    expect(query.sql).toContain('"device_token"."token" =');
    expect(query.sql).toContain('"device_token"."user_id" =');
    expect(query.params).toContain("deadbeef");
    expect(query.params).toContain("u1");
  });

  it("rejects invalid tokens", async () => {
    expect((await DELETE(request("DELETE", { token: "" }))).status).toBe(400);
    expect(db.delete).not.toHaveBeenCalled();
  });
});
