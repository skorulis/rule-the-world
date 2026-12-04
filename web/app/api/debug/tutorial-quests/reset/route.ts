import { eq } from "drizzle-orm";
import { NextResponse } from "next/server";
import { user } from "@/db/auth-schema";
import { tutorialQuestClaim } from "@/db/schema";
import { jsonError, requireSession, serverError } from "@/lib/api/route-helpers";
import { db } from "@/lib/db";

export const dynamic = "force-dynamic";

export async function POST(request: Request) {
  if (process.env.NODE_ENV !== "development") return jsonError("Not found", 404);
  try {
    const session = await requireSession(request);
    if (session instanceof NextResponse) return session;
    const reset = await db.transaction(async (tx) => {
      const locked = await tx.select({ id: user.id }).from(user).where(eq(user.id, session.user.id)).for("update");
      if (!locked.length) return false;
      await tx.delete(tutorialQuestClaim).where(eq(tutorialQuestClaim.userId, session.user.id));
      return true;
    });
    if (!reset) return jsonError("Player not found", 404);
    return NextResponse.json({ reset }, { headers: { "Cache-Control": "private, no-store" } });
  } catch (error) {
    return serverError("Tutorial reset failed", error, "Unable to reset tutorial quests");
  }
}
