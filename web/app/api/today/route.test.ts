import { beforeEach, describe, expect, it, vi } from "vitest";

vi.mock("@/lib/auth", () => ({ auth: { api: { getSession: vi.fn() } } }));
vi.mock("@/lib/quests/daily-quests", () => ({ getToday: vi.fn(), QuestError: class extends Error {} }));

import { auth } from "@/lib/auth";
import { getToday } from "@/lib/quests/daily-quests";
import { GET } from "./route";

beforeEach(() => {
  vi.resetAllMocks();
  vi.mocked(auth.api.getSession).mockResolvedValue({ user: { id: "u1" }, session: {} } as never);
});

describe("GET /api/today", () => {
  it("requires an authenticated player", async () => {
    vi.mocked(auth.api.getSession).mockResolvedValueOnce(null);
    expect((await GET(new Request("http://test/api/today"))).status).toBe(401);
    expect(getToday).not.toHaveBeenCalled();
  });

  it("returns private server state for the authenticated player", async () => {
    const today = { day: "2026-11-30", serverNow: "2026-11-30T12:00:00Z", resetsAt: "2026-12-01T00:00:00Z", quests: [] };
    vi.mocked(getToday).mockResolvedValueOnce(today);
    const response = await GET(new Request("http://test/api/today"));
    expect(response.headers.get("cache-control")).toBe("private, no-store");
    expect(await response.json()).toEqual(today);
    expect(getToday).toHaveBeenCalledExactlyOnceWith("u1");
  });
});
