export const battleFormulaVersion = 1;

export interface BattleInputs {
  attackerScore: number;
  defenderScore: number;
  attackerNeighbors: number;
  defenderNeighbors: number;
}

export interface BattleDiagnostics {
  probabilityBasisPoints: number;
  formulaVersion: number;
}

export function battleProbability(strength: number, inputs: BattleInputs): number {
  const { attackerScore, defenderScore, attackerNeighbors: a, defenderNeighbors: d } = inputs;
  if (!Number.isFinite(strength) || strength <= 0 ||
    !Number.isFinite(attackerScore) || attackerScore < 0 ||
    !Number.isFinite(defenderScore) || defenderScore < 0 ||
    !Number.isInteger(a) || a < 0 || !Number.isInteger(d) || d < 0 || a + d > 6) {
    throw new Error("Invalid Battle inputs");
  }
  const numerator = strength * 4 ** a * 3 ** d;
  const opposition = Math.max(0, defenderScore - attackerScore) * 3 ** a * 4 ** d;
  return Math.round(Math.min(0.99, Math.max(0.05, numerator / (numerator + opposition))) * 10000);
}
