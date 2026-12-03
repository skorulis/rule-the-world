import { getResolution, isValidCell } from "h3-js";
import { NextResponse } from "next/server";
import { jsonError, parsePositiveId, readJsonBody, RequestTimer, requireSession, serverError } from "@/lib/api/route-helpers";
import { consumePowerUp, ConsumePowerUpError } from "@/lib/powerups/consume-powerup";
import { powerUpDefinition } from "@/lib/powerups/powerups";
import type { BattleDiagnostics } from "@/lib/powerups/battle";

export const dynamic = "force-dynamic";

const maxCells = 16;

export async function POST(request: Request) {
  const timer = new RequestTimer();
  try {
    const session = await requireSession(request, timer);
    if (session instanceof NextResponse) return session;
    const body = await readJsonBody(request);
    if (body instanceof NextResponse) return body;

    const id = parsePositiveId(body.powerup);
    const definition = id === null ? undefined : powerUpDefinition(id);
    if (!definition) return jsonError("Unknown power-up", 400);

    const rawCells = body.cells;
    if (!Array.isArray(rawCells) || rawCells.length === 0 || rawCells.length > maxCells
      || !rawCells.every((cell) => typeof cell === "string")) {
      return jsonError("Invalid tiles", 400);
    }
    if (!rawCells.every((cell) => isValidCell(cell) && getResolution(cell) === 10)) {
      return jsonError("Invalid tiles", 400);
    }
    const cells = rawCells.map((cell) => BigInt(`0x${cell}`));
    let battle: BattleDiagnostics | undefined;
    if (definition.type === "battle") {
      const diagnostic = body.battle as Record<string, unknown> | undefined;
      if (cells.length !== 1 || !diagnostic ||
        !Number.isInteger(diagnostic.probabilityBasisPoints) ||
        (diagnostic.probabilityBasisPoints as number) < 0 || (diagnostic.probabilityBasisPoints as number) > 10000 ||
        !Number.isSafeInteger(diagnostic.formulaVersion) || (diagnostic.formulaVersion as number) < 1) {
        return jsonError("Invalid battle preview", 400);
      }
      battle = { probabilityBasisPoints: diagnostic.probabilityBasisPoints as number,
        formulaVersion: diagnostic.formulaVersion as number };
    }

    const result = await timer.time("consume", () => consumePowerUp(session.user.id, definition, cells, battle));
    return NextResponse.json(result, { headers: { "Cache-Control": "private, no-store" } });
  } catch (error) {
    if (error instanceof ConsumePowerUpError) return jsonError(error.message, error.status);
    return serverError("Power-up consume failed", error, "Unable to consume power-up");
  } finally {
    timer.log("POST /api/powerup/consume");
  }
}
