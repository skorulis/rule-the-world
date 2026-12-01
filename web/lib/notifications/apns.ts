import { ApnsClient, ApnsError, Errors, Host, Notification } from "apns2";
import { eq } from "drizzle-orm";
import { deviceToken } from "@/db/schema";
import { db } from "@/lib/db";

export type PushEnvironment = "development" | "production";

export interface PushDevice {
  token: string;
  environment: PushEnvironment;
}

export type PushResult = "sent" | "failed" | "skipped";

export interface PushOutcome {
  result: PushResult;
  /** APNs rejection reason or internal error message, for debugging. */
  reason?: string;
}

export interface PushSender {
  send(device: PushDevice, body: string): Promise<PushOutcome>;
  close(): Promise<void>;
}

/** Whether the APNs credential env vars are all present. */
export function isPushConfigured(): boolean {
  return apnsConfig() !== null;
}

interface ApnsConfig {
  team: string;
  keyId: string;
  signingKey: Buffer;
  topic: string;
}

const deadTokenReasons = new Set<string>([
  Errors.badDeviceToken,
  Errors.unregistered,
  Errors.deviceTokenNotForTopic,
]);

function apnsConfig(): ApnsConfig | null {
  const team = process.env.APNS_TEAM_ID;
  const keyId = process.env.APNS_KEY_ID;
  const encodedKey = process.env.APNS_AUTH_KEY;
  if (!team || !keyId || !encodedKey) return null;
  return {
    team,
    keyId,
    signingKey: Buffer.from(encodedKey, "base64"),
    topic: process.env.APNS_TOPIC ?? "com.skorulis.RuleTheWorld",
  };
}

/**
 * Sends alert pushes over APNs token auth (`APNS_AUTH_KEY` is the base64-encoded
 * .p8). Tokens APNs reports as dead are removed from `device_token`. When the
 * credentials aren't configured every send reports `skipped` so the job still
 * completes in environments without APNs (local dev, tests).
 */
export function createPushSender(): PushSender {
  const config = apnsConfig();
  if (!config) {
    console.warn("APNs credentials not configured; push notifications skipped");
    return { send: async () => ({ result: "skipped" }), close: async () => {} };
  }
  const clients = new Map<PushEnvironment, ApnsClient>();
  const clientFor = (environment: PushEnvironment) => {
    let client = clients.get(environment);
    if (!client) {
      client = new ApnsClient({
        team: config.team,
        keyId: config.keyId,
        signingKey: config.signingKey,
        defaultTopic: config.topic,
        host: environment === "production" ? Host.production : Host.development,
      });
      clients.set(environment, client);
    }
    return client;
  };

  return {
    async send(device, body) {
      const notification = new Notification(device.token, {
        alert: { title: "Rule the World", body },
        sound: "default",
      });
      try {
        await clientFor(device.environment).send(notification);
        return { result: "sent" };
      } catch (error) {
        if (error instanceof ApnsError && deadTokenReasons.has(error.reason)) {
          await db.delete(deviceToken).where(eq(deviceToken.token, device.token));
          return { result: "failed", reason: error.reason };
        }
        const reason = error instanceof ApnsError ? error.reason
          : error instanceof Error ? error.message : String(error);
        console.error(`Push to ${device.environment} token failed`, error);
        return { result: "failed", reason };
      }
    },
    async close() {
      await Promise.all([...clients.values()].map((client) => client.close()));
    },
  };
}
