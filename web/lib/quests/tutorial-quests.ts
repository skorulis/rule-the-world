import { and, eq, gt, sql } from "drizzle-orm";
import { user } from "@/db/auth-schema";
import { hexVisit, tutorialQuestClaim } from "@/db/schema";
import { db } from "@/lib/db";
import type { QuestTransaction } from "./progress";
import { tutorialDefinitions } from "./tutorial-catalog";
import { unlockedFeatures } from "./tutorial-access";

export class TutorialQuestError extends Error {
  constructor(message: string, readonly status = 400) { super(message); }
}

async function tutorialState(tx: QuestTransaction, userId: string) {
  const claims = await tx.select().from(tutorialQuestClaim).where(eq(tutorialQuestClaim.userId, userId));
  const definition = tutorialDefinitions.find((quest) => !claims.some((claim) => claim.questId === quest.id));
  const features = unlockedFeatures(claims);
  const access = { unlockedFeatures: features, dailyRewardsUnlocked: features.includes("daily_rewards") };
  if (!definition) return { activeQuest: null, ...access };
  let count = 0;
  if (definition.goal.type === "visit_tiles") {
    const [counts] = await tx.select({ count: sql<number>`count(*)::int` }).from(hexVisit)
      .where(and(eq(hexVisit.userId, userId), gt(hexVisit.total, 0)));
    count = counts.count;
  } else if (definition.goal.type === "purchase_box") {
    const [player] = await tx.select({ boxesPurchased: user.boxesPurchased }).from(user).where(eq(user.id, userId));
    count = player?.boxesPurchased ?? 0;
  } else {
    const [player] = await tx.select({ stipendDay: user.stipendDay }).from(user).where(eq(user.id, userId));
    count = player?.stipendDay ? 1 : 0;
  }
  const progress = Math.min(count, definition.goal.target);
  return { activeQuest: { ...definition, progress, completed: progress >= definition.goal.target }, ...access };
}

export async function getTutorialQuests(userId: string) {
  return db.transaction(async (tx) => {
    const locked = await tx.select({ id: user.id }).from(user).where(eq(user.id, userId)).for("update");
    if (!locked.length) throw new TutorialQuestError("Player not found", 404);
    return tutorialState(tx, userId);
  });
}

export async function claimTutorialQuest(userId: string, questId: number) {
  return db.transaction(async (tx) => {
    const [locked] = await tx.select({ id: user.id, coins: user.coins, totalEarnings: user.totalEarnings })
      .from(user).where(eq(user.id, userId)).for("update");
    if (!locked) throw new TutorialQuestError("Player not found", 404);
    if (!tutorialDefinitions.some((quest) => quest.id === questId)) throw new TutorialQuestError("Unknown tutorial quest", 404);
    const existing = await tx.select().from(tutorialQuestClaim).where(and(
      eq(tutorialQuestClaim.userId, userId), eq(tutorialQuestClaim.questId, questId),
    ));
    if (existing.length) return {
      credited: 0, coins: locked.coins ?? 0, totalEarnings: locked.totalEarnings ?? 0,
      ...await tutorialState(tx, userId),
    };
    const { activeQuest } = await tutorialState(tx, userId);
    if (activeQuest?.id !== questId) throw new TutorialQuestError("Complete the current tutorial quest first", 409);
    if (!activeQuest.completed) throw new TutorialQuestError("Quest is not complete", 409);
    const credited = activeQuest.reward.type === "coins" ? activeQuest.reward.amount : 0;
    await tx.insert(tutorialQuestClaim).values({ userId, questId, claimedAt: new Date(), coinReward: credited });
    const [balance] = await tx.update(user).set({
      coins: sql`coalesce(${user.coins}, 0) + ${credited}`,
      totalEarnings: sql`coalesce(${user.totalEarnings}, 0) + ${credited}`,
    }).where(eq(user.id, userId)).returning({ coins: user.coins, totalEarnings: user.totalEarnings });
    return { credited, ...balance, ...await tutorialState(tx, userId) };
  });
}
