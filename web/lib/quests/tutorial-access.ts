import { sql } from "drizzle-orm";
import { tutorialQuestClaim } from "@/db/schema";

export const dailyRewardsUnlockQuestId = 1;

export function dailyRewardsAccess(userId: string) {
  return sql<boolean>`exists (select 1 from ${tutorialQuestClaim}
    where ${tutorialQuestClaim.userId} = ${userId}
    and ${tutorialQuestClaim.questId} = ${dailyRewardsUnlockQuestId})`;
}
