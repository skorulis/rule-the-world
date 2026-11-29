import { describe, expect, it, vi } from "vitest";

vi.mock("better-auth", () => ({ betterAuth: vi.fn(() => ({})) }));
vi.mock("better-auth/adapters/drizzle", () => ({ drizzleAdapter: vi.fn(() => ({})) }));
vi.mock("better-auth/plugins", () => ({ bearer: vi.fn(() => ({})) }));
vi.mock("@/lib/db", () => ({ db: {} }));

import { betterAuth } from "better-auth";
import "./auth";

describe("native Apple authentication configuration", () => {
  const options = vi.mocked(betterAuth).mock.calls[0][0]!;

  it("limits Apple tokens to the native bundle ID and preserves Google", () => {
    expect(options.socialProviders?.apple).toMatchObject({
      clientId: "com.skorulis.RuleTheWorld",
      appBundleIdentifier: "com.skorulis.RuleTheWorld",
    });
    expect(options.socialProviders?.google).toBeDefined();
    expect(options.account?.accountLinking?.trustedProviders).toEqual(["google", "apple"]);
  });

  it("rejects unverified Apple emails before trusted-provider linking", () => {
    const apple = options.socialProviders?.apple;
    expect(apple).toBeTypeOf("object");
    const mapProfile = (apple as unknown as { mapProfileToUser: (profile: Record<string, unknown>) => unknown }).mapProfileToUser;
    expect(mapProfile({ email_verified: true })).toEqual({});
    expect(mapProfile({ email_verified: "true" })).toEqual({});
    expect(() => mapProfile({ email_verified: false })).toThrow("verified email");
    expect(() => mapProfile({ email_verified: "false" })).toThrow("verified email");
    expect(() => mapProfile({})).toThrow("verified email");
  });
});
