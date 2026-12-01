import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";

vi.mock("@/lib/snapshots/daily-snapshots", () => ({ snapshotDay: vi.fn() }));

import { snapshotDay } from "@/lib/snapshots/daily-snapshots";
import { GET } from "./route";

const summary = {
  day: "2026-12-02", users: 1, snapshots: 1, notifications: 1,
  sent: 1, failed: 0, skipped: 0, durationMs: 1,
};
const request = (authorization?: string) => new Request("http://test/api/cron/user_snapshots", {
  headers: authorization ? { authorization } : {},
});

beforeEach(() => {
  vi.clearAllMocks();
  vi.mocked(snapshotDay).mockResolvedValue(summary);
});

afterEach(() => {
  vi.unstubAllEnvs();
});

describe("GET /api/cron/user_snapshots", () => {
  it("rejects requests without the cron secret", async () => {
    vi.stubEnv("CRON_SECRET", "s3cret");
    expect((await GET(request())).status).toBe(401);
    expect((await GET(request("Bearer wrong"))).status).toBe(401);
    expect(snapshotDay).not.toHaveBeenCalled();
  });

  it("runs with the correct cron secret", async () => {
    vi.stubEnv("CRON_SECRET", "s3cret");
    const response = await GET(request("Bearer s3cret"));
    expect(response.status).toBe(200);
    expect(await response.json()).toEqual(summary);
  });

  it("sanitizes failures", async () => {
    vi.stubEnv("CRON_SECRET", "");
    const logger = vi.spyOn(console, "error").mockImplementation(() => {});
    try {
      vi.mocked(snapshotDay).mockRejectedValueOnce(new Error("private SQL"));
      const response = await GET(request());
      expect(response.status).toBe(500);
      expect(await response.json()).toEqual({ error: "Unable to snapshot user progress" });
    } finally {
      logger.mockRestore();
    }
  });
});
