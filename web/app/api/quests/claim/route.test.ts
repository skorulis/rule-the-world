import { beforeEach, describe, expect, it, vi } from "vitest";

vi.mock("@/lib/auth", () => ({ auth: { api: { getSession: vi.fn() } } }));
vi.mock("@/lib/quests/daily-quests", () => ({ claimQuest: vi.fn(), QuestError: class extends Error {
  constructor(message: string, readonly status = 400) { super(message); }
} }));

import { auth } from "@/lib/auth";
import { claimQuest, QuestError } from "@/lib/quests/daily-quests";
import { POST } from "./route";

const request = (body: unknown = { day: "2026-11-30", questId: "2026-11-30/common" }) =>
  new Request("http://test/api/quests/claim", { method: "POST", body: JSON.stringify(body) });

beforeEach(() => {
  vi.resetAllMocks();
  vi.mocked(auth.api.getSession).mockResolvedValue({ user: { id: "u1" }, session: {} } as never);
});

describe("POST /api/quests/claim", () => {
  it("requires authentication", async () => {
    vi.mocked(auth.api.getSession).mockResolvedValueOnce(null);
    expect((await POST(request())).status).toBe(401);
    expect(claimQuest).not.toHaveBeenCalled();
  });

  it.each([{}, { day: "bad", questId: "common" }, { day: "2026-11-30", questId: 1 }])("rejects malformed claims %#", async (body) => {
    expect((await POST(request(body))).status).toBe(400);
    expect(claimQuest).not.toHaveBeenCalled();
  });

  it("only passes authenticated identity and quest selection to the server", async () => {
    vi.mocked(claimQuest).mockResolvedValueOnce({ credited: 25, coins: 35, totalEarnings: 45,
      today: { day: "2026-11-30", serverNow: "", resetsAt: "", quests: [] } });
    const response = await POST(request({ day: "2026-11-30", questId: "2026-11-30/common", coinReward: 99999, userId: "other" }));
    expect(response.status).toBe(200);
    expect(response.headers.get("cache-control")).toBe("private, no-store");
    expect(claimQuest).toHaveBeenCalledExactlyOnceWith("u1", "2026-11-30", "2026-11-30/common");
  });

  it("returns an expired/incomplete claim as a conflict", async () => {
    vi.mocked(claimQuest).mockRejectedValueOnce(new QuestError("This quest has expired", 409));
    const response = await POST(request());
    expect(response.status).toBe(409);
    expect(await response.json()).toEqual({ error: "This quest has expired" });
  });
});
