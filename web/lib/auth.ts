import { betterAuth } from "better-auth";
import { drizzleAdapter } from "better-auth/adapters/drizzle";
import { bearer } from "better-auth/plugins";
import { db } from "@/lib/db";
import { createSessionStorage } from "@/lib/session-storage";

export const auth = betterAuth({
  secret: process.env.BETTER_AUTH_SECRET,
  baseURL: process.env.BETTER_AUTH_URL,
  database: drizzleAdapter(db, { provider: "pg" }),
  // Session lookups hit Redis first; Postgres remains the source of truth and
  // the fallback on cache misses (storeSessionInDatabase).
  secondaryStorage: createSessionStorage(),
  session: {
    expiresIn: 60 * 60 * 24 * 30, // 30 days
    updateAge: 60 * 60 * 24, // extend expiry when used at least once per day
    storeSessionInDatabase: true,
  },
  emailAndPassword: {
    enabled: true,
    requireEmailVerification: false,
  },
  // clientId accepts an array: the first entry (web) drives the code flow,
  // all entries are accepted as the `aud` when verifying a native idToken.
  // Link a social sign-in to an existing account with the same verified email,
  // so users can mix email/password and Google on the same account.
  account: {
    accountLinking: {
      enabled: true,
      trustedProviders: ["google", "apple"],
      // Email/password users aren't email-verified; safe to relax because
      // trusted providers like Google verify the email on their side.
      requireLocalEmailVerified: false,
    },
  },
  socialProviders: {
    apple: {
      clientId: "com.skorulis.RuleTheWorld",
      appBundleIdentifier: "com.skorulis.RuleTheWorld",
      mapProfileToUser(profile) {
        if (profile.email_verified !== true && profile.email_verified !== "true") {
          throw new Error("Apple sign-in requires a verified email address.");
        }
        return {};
      },
    },
    google: {
      clientId: [
        process.env.GOOGLE_CLIENT_ID as string,
        process.env.GOOGLE_IOS_CLIENT_ID as string,
      ],
      clientSecret: process.env.GOOGLE_CLIENT_SECRET as string,
    },
  },
  // `bearer()` lets the iOS app authenticate with `Authorization: Bearer <token>`
  // (token comes back in the `set-auth-token` response header on sign-in/sign-up).
  plugins: [bearer()],
});

export type Session = typeof auth.$Infer.Session;
