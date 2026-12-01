import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";

const send = vi.fn();
const close = vi.fn();

vi.mock("@/lib/auth", () => ({ auth: { api: { getSession: vi.fn() } } }));
vi.mock("@/lib/db", () => ({ db: { execute: vi.fn(), select: vi.fn() } }));
vi.mock("@/lib/notifications/apns", () => ({
  createPushSender: vi.fn(() => ({ send, close })),
  isPushConfigured: vi.fn(() => true),
}));

import { auth } from "@/lib/auth";
import { db } from "@/lib/db";
import { isPushConfigured } from "@/lib/notifications/apns";
import { POST } from "./route";

const request = () => new Request("http://test/api/debug/test_push", { method: "POST" });
const selectWhere = vi.fn();

beforeEach(() => {
  vi.resetAllMocks();
  vi.mocked(auth.api.getSession).mockResolvedValue({ user: { id: "u1" }, session: {} } as never);
  vi.mocked(db.execute).mockResolvedValue([] as never);
  selectWhere.mockResolvedValue([{ token: "t1", environment: "development" }]);
  vi.mocked(db.select).mockReturnValue({ from: () => ({ where: selectWhere }) } as never);
  vi.mocked(isPushConfigured).mockReturnValue(true);
  send.mockResolvedValue({ result: "sent" });
});

afterEach(() => {
  vi.unstubAllEnvs();
});

describe("POST /api/debug/test_push", () => {
  it("requires authentication", async () => {
    vi.mocked(auth.api.getSession).mockResolvedValueOnce(null);
    expect((await POST(request())).status).toBe(401);
  });

  it("fails when APNs credentials are missing", async () => {
    vi.mocked(isPushConfigured).mockReturnValueOnce(false);
    const response = await POST(request());
    expect(response.status).toBe(503);
    expect(await response.json()).toEqual({ error: "APNs credentials not configured" });
    expect(send).not.toHaveBeenCalled();
  });

  it("fails when the user has no enabled tokens", async () => {
    selectWhere.mockResolvedValueOnce([]);
    const response = await POST(request());
    expect(response.status).toBe(400);
    expect(await response.json()).toEqual({ error: "No enabled device tokens registered" });
  });

  it("sends a test push to every enabled token", async () => {
    const response = await POST(request());
    expect(response.status).toBe(200);
    expect(await response.json()).toEqual({ tokens: 1, sent: 1, failed: 0, reasons: [] });
    expect(send).toHaveBeenCalledWith(
      { token: "t1", environment: "development" },
      "This is a test push from the debug menu.",
    );
    expect(close).toHaveBeenCalled();
  });

  it("reports APNs failure reasons with a 502", async () => {
    send.mockResolvedValueOnce({ result: "failed", reason: "BadDeviceToken" });
    const response = await POST(request());
    expect(response.status).toBe(502);
    expect(await response.json()).toEqual({
      tokens: 1, sent: 0, failed: 1, reasons: ["BadDeviceToken"],
    });
  });
});
