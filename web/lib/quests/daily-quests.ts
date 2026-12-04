import { and, eq, sql } from "drizzle-orm";
import { user } from "@/db/auth-schema";
import { dailyQuest, questActivity, questClaim } from "@/db/schema";
import { db } from "@/lib/db";
import { nextDailyReset, utcDay } from "@/lib/powerups/daily-reward";
import { questRarities, selectQuests } from "./quests";
import type { QuestTransaction } from "./progress";
import { featureAccess } from "./tutorial-access";

export class QuestError extends Error {
  constructor(message: string, readonly status = 400) { super(message); }
}

export async function todayState(tx: QuestTransaction, userId: string, now: Date) {
  const day = utcDay(now);
  await tx.insert(dailyQuest).values(selectQuests().map(({ id, ...quest }) => ({
    ...quest, catalogId: id, day,
  }))).onConflictDoNothing();
  const definitions = await tx.select().from(dailyQuest).where(eq(dailyQuest.day, day));
  const [counts] = await tx.select({
    total: sql<number>`count(*)::int`,
    newTiles: sql<number>`count(*) filter (where ${questActivity.isNew})::int`,
  }).from(questActivity).where(and(eq(questActivity.userId, userId), eq(questActivity.day, day)));
  const claims = await tx.select().from(questClaim).where(and(eq(questClaim.userId, userId), eq(questClaim.day, day)));
  return {
    day, serverNow: now.toISOString(), resetsAt: nextDailyReset(now).toISOString(),
    quests: definitions.sort((a, b) => questRarities.indexOf(a.rarity) - questRarities.indexOf(b.rarity)).map((quest) => {
      const progress = Math.min(quest.value, quest.type === "visit_tiles" ? counts.total : counts.newTiles);
      return { ...quest, id: `${day}/${quest.rarity}`, progress, completed: progress >= quest.value,
        claimed: claims.some((claim) => claim.rarity === quest.rarity) };
    }),
  };
}

export async function getToday(userId: string) {
  return db.transaction(async (tx) => {
    const locked = await tx.select({ id: user.id }).from(user).where(eq(user.id, userId)).for("update");
    if (!locked.length) throw new QuestError("Player not found", 404);
    return todayState(tx, userId, new Date());
  });
}

export async function claimQuest(userId: string, day: string, questId: string) {
  return db.transaction(async (tx) => {
    const [locked] = await tx.select({ id: user.id, coins: user.coins, totalEarnings: user.totalEarnings,
      dailyRewardsUnlocked: featureAccess(userId, "daily_rewards") })
      .from(user).where(eq(user.id, userId)).for("update");
    if (!locked) throw new QuestError("Player not found", 404);
    if (!locked.dailyRewardsUnlocked) throw new QuestError("Unlock Daily Rewards through the tutorial first", 403);
    const now = new Date();
    if (day !== utcDay(now)) throw new QuestError("This quest has expired", 409);
    const today = await todayState(tx, userId, now);
    const quest = today.quests.find((quest) => quest.id === questId);
    if (!quest) throw new QuestError("Unknown daily quest", 404);
    if (!quest.completed) throw new QuestError("Quest is not complete", 409);
    if (quest.claimed) return { credited: 0, coins: locked.coins ?? 0, totalEarnings: locked.totalEarnings ?? 0, today };
    await tx.insert(questClaim).values({ userId, day, rarity: quest.rarity, claimedAt: now, coinReward: quest.coinReward });
    const [balance] = await tx.update(user).set({
      coins: sql`coalesce(${user.coins}, 0) + ${quest.coinReward}`,
      totalEarnings: sql`coalesce(${user.totalEarnings}, 0) + ${quest.coinReward}`,
    }).where(eq(user.id, userId)).returning({ coins: user.coins, totalEarnings: user.totalEarnings });
    quest.claimed = true;
    return { credited: quest.coinReward, ...balance, today };
  });
}
