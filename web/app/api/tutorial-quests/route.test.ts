import { beforeEach, describe, expect, it, vi } from "vitest";

vi.mock("@/lib/auth", () => ({ auth: { api: { getSession: vi.fn() } } }));
vi.mock("@/lib/db", () => ({ db: { execute: vi.fn() } }));
vi.mock("@/lib/quests/tutorial-quests", () => ({ getTutorialQuests: vi.fn(), claimTutorialQuest: vi.fn(),
  TutorialQuestError: class extends Error {
    constructor(message: string, readonly status = 400) { super(message); }
  } }));

import { auth } from "@/lib/auth";
import { claimTutorialQuest, getTutorialQuests, TutorialQuestError } from "@/lib/quests/tutorial-quests";
import { GET } from "./route";
import { POST } from "./claim/route";

const request = (body: unknown = { questId: 1 }) => new Request("http://test/api/tutorial-quests/claim", {
  method: "POST", body: JSON.stringify(body),
});

beforeEach(() => {
  vi.resetAllMocks();
  vi.mocked(auth.api.getSession).mockResolvedValue({ user: { id: "u1" }, session: {} } as never);
});

describe("tutorial API", () => {
  it("requires authentication for reading and claiming", async () => {
    vi.mocked(auth.api.getSession).mockResolvedValue(null);
    expect((await GET(new Request("http://test/api/tutorial-quests"))).status).toBe(401);
    expect((await POST(request())).status).toBe(401);
    expect(getTutorialQuests).not.toHaveBeenCalled();
    expect(claimTutorialQuest).not.toHaveBeenCalled();
  });

  it("reads only the authenticated player's state without caching", async () => {
    vi.mocked(getTutorialQuests).mockResolvedValue({ activeQuest: null, unlockedFeatures: ["daily_rewards"], dailyRewardsUnlocked: true });
    const response = await GET(new Request("http://test/api/tutorial-quests?userId=other"));
    expect(response.status).toBe(200);
    expect(response.headers.get("cache-control")).toBe("private, no-store");
    expect(getTutorialQuests).toHaveBeenCalledExactlyOnceWith("u1");
  });

  it.each([{}, { questId: "1" }, { questId: -1 }, { questId: 1.5 }, { questId: 2_147_483_648 }])(
    "rejects malformed claims %#", async (body) => {
      expect((await POST(request(body))).status).toBe(400);
      expect(claimTutorialQuest).not.toHaveBeenCalled();
    },
  );

  it("ignores client identity, progress and reward values", async () => {
    vi.mocked(claimTutorialQuest).mockResolvedValue({ credited: 0, coins: 10, totalEarnings: 20, activeQuest: null, unlockedFeatures: ["daily_rewards"], dailyRewardsUnlocked: true });
    const response = await POST(request({ questId: 1, userId: "other", progress: 999, reward: 999 }));
    expect(response.status).toBe(200);
    expect(response.headers.get("cache-control")).toBe("private, no-store");
    expect(claimTutorialQuest).toHaveBeenCalledExactlyOnceWith("u1", 1);
  });

  it("returns incomplete claims as conflicts", async () => {
    vi.mocked(claimTutorialQuest).mockRejectedValue(new TutorialQuestError("Quest is not complete", 409));
    expect((await POST(request())).status).toBe(409);
  });
});
