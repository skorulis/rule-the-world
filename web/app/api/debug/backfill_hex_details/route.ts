import { NextResponse } from "next/server";
import { serverError } from "@/lib/api/route-helpers";
import { calculateRankings } from "@/lib/rankings/calculate-rankings";
import { backfillHexDetails } from "@/lib/regions/backfill-hex-details";

export const dynamic = "force-dynamic";
export const maxDuration = 300;

export async function GET() {
  try {
    const backfill = await backfillHexDetails();
    const rankings = await calculateRankings();
    return NextResponse.json({ backfill, rankings }, { headers: { "Cache-Control": "private, no-store" } });
  } catch (error) {
    return serverError("Debug backfill hex details failed", error, "Unable to backfill hex details");
  }
}

export const POST = GET;
