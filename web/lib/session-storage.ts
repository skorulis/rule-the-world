import { Redis } from "@upstash/redis";
import type { SecondaryStorage } from "better-auth/db";

/**
 * Redis-backed better-auth secondary storage, used to cache session lookups so
 * authenticated routes skip the Postgres session query entirely.
 *
 * Accepts either the Upstash integration env vars (UPSTASH_REDIS_REST_*) or the
 * Vercel KV Marketplace ones (KV_REST_API_*). Returns undefined when unconfigured
 * so local development keeps working without Redis.
 */
export function createSessionStorage(): SecondaryStorage | undefined {
  const url = process.env.UPSTASH_REDIS_REST_URL ?? process.env.KV_REST_API_URL;
  const token = process.env.UPSTASH_REDIS_REST_TOKEN ?? process.env.KV_REST_API_TOKEN;
  if (!url || !token) return undefined;

  // automaticDeserialization: false — better-auth JSON.parse()s the raw value
  // itself; letting Upstash deserialize would hand it an object it can't read.
  const redis = new Redis({ url, token, automaticDeserialization: false });

  return {
    get: async (key) => redis.get<string>(key),
    getAndDelete: async (key) => redis.getdel<string>(key),
    increment: async (key, ttl) => {
      const value = await redis.incr(key);
      if (value === 1) await redis.expire(key, ttl);
      return value;
    },
    set: async (key, value, ttl) => {
      await redis.set(key, value, ttl === undefined ? {} : { ex: ttl });
    },
    delete: async (key) => {
      await redis.del(key);
    },
  };
}
