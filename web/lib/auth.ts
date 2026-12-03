import { sql } from "drizzle-orm";
import { betterAuth } from "better-auth";
import { drizzleAdapter } from "better-auth/adapters/drizzle";
import { bearer } from "better-auth/plugins";
import { user } from "@/db/auth-schema";
import { db } from "@/lib/db";
import { authMessage, recordPlayerEvents } from "@/lib/events/player-events";

export const auth = betterAuth({
  secret: process.env.BETTER_AUTH_SECRET,
  baseURL: process.env.BETTER_AUTH_URL,
  database: drizzleAdapter(db, { provider: "pg" }),
  databaseHooks: {
    user: {
      create: {
        after: async (created) => {
          try {
            await recordPlayerEvents(db, [{ userId: created.id, message: authMessage("sign_up") }]);
          } catch (error) {
            console.error("Failed to record sign-up event", error);
          }
        },
      },
    },
    session: {
      create: {
        after: async (session) => {
          try {
            // Sign-up also creates a session; skip the duplicate sign-in event
            // when the account was created moments ago.
            const rows = await db.execute<{ created_at: string }>(sql`
              select ${user.createdAt}::text as created_at from ${user}
              where ${user.id} = ${session.userId}
            `);
            const createdAt = rows[0]?.created_at ? Date.parse(rows[0].created_at) : NaN;
            if (!Number.isNaN(createdAt) && Date.now() - createdAt < 60_000) return;
            await recordPlayerEvents(db, [{ userId: session.userId, message: authMessage("sign_in") }]);
          } catch (error) {
            console.error("Failed to record sign-in event", error);
          }
        },
      },
    },
  },
  session: {
    expiresIn: 60 * 60 * 24 * 30, // 30 days
    updateAge: 60 * 60 * 24, // extend expiry when used at least once per day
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
