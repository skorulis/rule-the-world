// App-specific tables go here. Auth tables live in auth-schema.ts.
import { sql } from "drizzle-orm";
import { boolean, bigint, check, date, foreignKey, index, integer, numeric, pgTable, primaryKey, text, timestamp } from "drizzle-orm/pg-core";
import { user } from "./auth-schema";

export const hexVisit = pgTable("hex_visit", {
  userId: text("user_id").notNull().references(() => user.id, { onDelete: "cascade" }),
  cell: bigint("cell", { mode: "bigint" }).notNull(),
  lastVisit: timestamp("last_visit", { withTimezone: true }).notNull(),
  score: numeric("score").notNull().default("0"),
  battlePenalty: numeric("battle_penalty").notNull().default("0"),
  total: integer("total").notNull().default(0),
  lastScore: numeric("last_score").notNull().default("0"),
}, (table) => [
  primaryKey({ columns: [table.userId, table.cell] }),
  check("hex_visit_battle_penalty_nonnegative", sql`${table.battlePenalty} >= 0 AND ${table.battlePenalty} < 'Infinity'::numeric`),
  check("hex_visit_total_nonnegative", sql`${table.total} >= 0`),
  check("hex_visit_score_nonnegative", sql`${table.score} >= 0 AND ${table.score} < 'Infinity'::numeric`),
  check("hex_visit_last_score_range", sql`${table.lastScore} BETWEEN 0 AND 1`),
]);

export const playerRanking = pgTable("player_ranking", {
  userId: text("user_id").notNull().references(() => user.id, { onDelete: "cascade" }),
  regionId: bigint("region_id", { mode: "number" }).notNull(),
  regionType: text("region_type").$type<"global" | "country" | "state" | "suburb">().notNull(),
  visitCount: integer("visit_count").notNull(),
  ownedCount: integer("owned_count").notNull(),
  rankNumber: integer("rank_number").notNull(),
}, (table) => [
  primaryKey({ columns: [table.userId, table.regionType, table.regionId] }),
  check("player_ranking_region_id_positive", sql`${table.regionId} > 0`),
  check("player_ranking_region_type_valid", sql`${table.regionType} IN ('global', 'country', 'state', 'suburb')`),
  check("player_ranking_visit_count_nonnegative", sql`${table.visitCount} >= 0`),
  check("player_ranking_owned_count_nonnegative", sql`${table.ownedCount} >= 0`),
  check("player_ranking_rank_number_positive", sql`${table.rankNumber} > 0`),
]);

export const tutorialQuestClaim = pgTable("tutorial_quest_claim", {
  userId: text("user_id").notNull().references(() => user.id, { onDelete: "cascade" }),
  questId: integer("quest_id").notNull(),
  claimedAt: timestamp("claimed_at", { withTimezone: true }).notNull(),
  coinReward: integer("coin_reward").notNull(),
}, (table) => [
  primaryKey({ columns: [table.userId, table.questId] }),
  check("tutorial_quest_claim_positive", sql`${table.questId} > 0 AND ${table.coinReward} >= 0`),
]);

export const dailyQuest = pgTable("daily_quest", {
  day: date("day").notNull(),
  rarity: text("rarity").$type<"common" | "rare" | "epic">().notNull(),
  catalogId: integer("catalog_id").notNull(),
  type: text("type").$type<"visit_tiles" | "visit_new_tiles">().notNull(),
  value: integer("value").notNull(),
  coinReward: integer("coin_reward").notNull(),
}, (table) => [
  primaryKey({ columns: [table.day, table.rarity] }),
  check("daily_quest_rarity_valid", sql`${table.rarity} IN ('common', 'rare', 'epic')`),
  check("daily_quest_type_valid", sql`${table.type} IN ('visit_tiles', 'visit_new_tiles')`),
  check("daily_quest_values_positive", sql`${table.catalogId} > 0 AND ${table.value} > 0 AND ${table.coinReward} > 0`),
]);

export const questActivity = pgTable("quest_activity", {
  userId: text("user_id").notNull().references(() => user.id, { onDelete: "cascade" }),
  day: date("day").notNull(),
  cell: bigint("cell", { mode: "bigint" }).notNull(),
  isNew: boolean("is_new").notNull(),
}, (table) => [primaryKey({ columns: [table.userId, table.day, table.cell] })]);

export const questClaim = pgTable("quest_claim", {
  userId: text("user_id").notNull().references(() => user.id, { onDelete: "cascade" }),
  day: date("day").notNull(),
  rarity: text("rarity").$type<"common" | "rare" | "epic">().notNull(),
  claimedAt: timestamp("claimed_at", { withTimezone: true }).notNull(),
  coinReward: integer("coin_reward").notNull(),
}, (table) => [
  primaryKey({ columns: [table.userId, table.day, table.rarity] }),
  foreignKey({ columns: [table.day, table.rarity], foreignColumns: [dailyQuest.day, dailyQuest.rarity] }),
  check("quest_claim_reward_positive", sql`${table.coinReward} > 0`),
]);

export const playerEvent = pgTable("player_event", {
  id: bigint("id", { mode: "number" }).generatedAlwaysAsIdentity(),
  userId: text("user_id").notNull().references(() => user.id, { onDelete: "cascade" }),
  createdAt: timestamp("created_at", { withTimezone: true }).notNull().defaultNow(),
  message: text("message").notNull(),
}, (table) => [
  index("player_event_user_created").on(table.userId, table.createdAt),
  check("player_event_message_nonempty", sql`length(${table.message}) > 0`),
]);

export const noRegion = BigInt(0);

export const regionType = { none: 0, country: 1, state: 2, suburb: 3 } as const;

export const hexDetails = pgTable("hex_details", {
  cell: bigint("cell", { mode: "bigint" }).notNull(),
  regionCountry: bigint("region_country", { mode: "bigint" }),
  regionState: bigint("region_state", { mode: "bigint" }),
  regionSuburb: bigint("region_suburb", { mode: "bigint" }),
}, (table) => [
  primaryKey({ columns: [table.cell] }),
  check("hex_details_region_country_positive", sql`${table.regionCountry} > 0`),
  check("hex_details_region_state_positive", sql`${table.regionState} > 0`),
  check("hex_details_region_suburb_positive", sql`${table.regionSuburb} > 0`),
]);

export const hexVisitUpload = pgTable("hex_visit_upload", {
  userId: text("user_id").notNull().references(() => user.id, { onDelete: "cascade" }),
  id: text("id").notNull(),
  cell: bigint("cell", { mode: "bigint" }).notNull(),
  count: integer("count").notNull(),
}, (table) => [
  primaryKey({ columns: [table.userId, table.id] }),
  check("hex_visit_upload_count_positive", sql`${table.count} > 0`),
]);

export const deviceToken = pgTable("device_token", {
  token: text("token").notNull(),
  userId: text("user_id").notNull().references(() => user.id, { onDelete: "cascade" }),
  platform: text("platform").notNull().default("apns"),
  environment: text("environment").notNull().default("development"),
  enabled: boolean("enabled").notNull().default(true),
  createdAt: timestamp("created_at", { withTimezone: true }).notNull().defaultNow(),
  lastSeenAt: timestamp("last_seen_at", { withTimezone: true }).notNull().defaultNow(),
}, (table) => [
  primaryKey({ columns: [table.token] }),
  check("device_token_token_nonempty", sql`length(${table.token}) BETWEEN 1 AND 256`),
  check("device_token_platform_valid", sql`${table.platform} IN ('apns')`),
  check("device_token_environment_valid", sql`${table.environment} IN ('development', 'production')`),
]);

export const userSnapshot = pgTable("user_snapshot", {
  userId: text("user_id").notNull().references(() => user.id, { onDelete: "cascade" }),
  day: date("day").notNull(),
  visitedCount: integer("visited_count").notNull(),
  ownedCount: integer("owned_count").notNull(),
  notifiedAt: timestamp("notified_at", { withTimezone: true }),
  createdAt: timestamp("created_at", { withTimezone: true }).notNull().defaultNow(),
}, (table) => [
  primaryKey({ columns: [table.userId, table.day] }),
  check("user_snapshot_visited_count_nonnegative", sql`${table.visitedCount} >= 0`),
  check("user_snapshot_owned_count_nonnegative", sql`${table.ownedCount} >= 0`),
]);

export const hexVisitDay = pgTable("hex_visit_day", {
  userId: text("user_id").notNull(),
  cell: bigint("cell", { mode: "bigint" }).notNull(),
  day: date("day").notNull(),
  score: numeric("score").notNull(),
}, (table) => [
  primaryKey({ columns: [table.userId, table.cell, table.day] }),
  foreignKey({ columns: [table.userId, table.cell], foreignColumns: [hexVisit.userId, hexVisit.cell] }).onDelete("cascade"),
  check("hex_visit_day_score_range", sql`${table.score} BETWEEN 0 AND 1`),
]);
