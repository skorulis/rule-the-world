import { PgDialect } from "drizzle-orm/pg-core";
import { expect, it, vi } from "vitest";
import { lockCells } from "./lock-cells";

it("locks unique cells serially in the same numeric order for every writer", async () => {
  const execute = vi.fn().mockResolvedValue([]);
  await lockCells({ execute } as never, [30, 2, 30, 10].map(BigInt));
  const queries = execute.mock.calls.map(([value]) => new PgDialect().sqlToQuery(value));
  expect(queries.map((query) => query.params)).toEqual([["2"], ["10"], ["30"]]);
  expect(queries.every((query) => query.sql.includes("pg_advisory_xact_lock"))).toBe(true);
});
