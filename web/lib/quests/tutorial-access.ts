import { inArray, sql } from "drizzle-orm";
import { tutorialQuestClaim } from "@/db/schema";
import { tutorialDefinitions } from "./tutorial-catalog";

// Quest rewards of type "unlock_<feature>" grant access to a client-visible
// feature once the quest is claimed.
export const unlockRewardPrefix = "unlock_";
export type TutorialFeature = "daily_rewards" | "maneuvers";

export function unlockedFeatures(claims: { questId: number }[]): TutorialFeature[] {
  const questFeature = new Map<number, TutorialFeature>(
    tutorialDefinitions.flatMap((definition) => definition.reward.type.startsWith(unlockRewardPrefix)
      ? [[definition.id, definition.reward.type.slice(unlockRewardPrefix.length) as TutorialFeature]]
      : []),
  );
  return [...new Set(claims.map((claim) => questFeature.get(claim.questId)).filter((f) => f != null))];
}

export function featureAccess(userId: string, feature: TutorialFeature) {
  const questIds = tutorialDefinitions
    .filter((definition) => definition.reward.type === `${unlockRewardPrefix}${feature}`)
    .map((definition) => definition.id);
  if (!questIds.length) return sql<boolean>`false`;
  return sql<boolean>`exists (select 1 from ${tutorialQuestClaim}
    where ${tutorialQuestClaim.userId} = ${userId}
    and ${inArray(tutorialQuestClaim.questId, questIds)})`;
}
