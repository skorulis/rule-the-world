import { describe, expect, it } from "vitest";
import { authMessage, rankChangeMessage, stipendMessage } from "./player-events";

describe("player event messages", () => {
  it("serializes rank changes as parseable JSON", () => {
    expect(JSON.parse(rankChangeMessage({
      direction: "gained", rank: 12, regionType: "state", region: 1159313263,
    }))).toEqual({
      type: "rank_change", direction: "gained", rank: 12,
      regionType: "state", region: 1159313263,
    });
  });

  it("serializes auth events as parseable JSON", () => {
    expect(JSON.parse(authMessage("sign_up"))).toEqual({ type: "auth", action: "sign_up" });
    expect(JSON.parse(authMessage("sign_in"))).toEqual({ type: "auth", action: "sign_in" });
  });

  it("serializes stipend events as parseable JSON", () => {
    expect(JSON.parse(stipendMessage(250))).toEqual({ type: "stipend", amount: 250 });
  });
});
