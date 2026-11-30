CREATE TABLE "daily_quest" (
	"day" date NOT NULL,
	"rarity" text NOT NULL,
	"catalog_id" integer NOT NULL,
	"type" text NOT NULL,
	"value" integer NOT NULL,
	"coin_reward" integer NOT NULL,
	CONSTRAINT "daily_quest_day_rarity_pk" PRIMARY KEY("day","rarity"),
	CONSTRAINT "daily_quest_rarity_valid" CHECK ("daily_quest"."rarity" IN ('common', 'rare', 'epic')),
	CONSTRAINT "daily_quest_type_valid" CHECK ("daily_quest"."type" IN ('visit_tiles', 'visit_new_tiles')),
	CONSTRAINT "daily_quest_values_positive" CHECK ("daily_quest"."catalog_id" > 0 AND "daily_quest"."value" > 0 AND "daily_quest"."coin_reward" > 0)
);
--> statement-breakpoint
CREATE TABLE "quest_activity" (
	"user_id" text NOT NULL,
	"day" date NOT NULL,
	"cell" bigint NOT NULL,
	"is_new" boolean NOT NULL,
	CONSTRAINT "quest_activity_user_id_day_cell_pk" PRIMARY KEY("user_id","day","cell")
);
--> statement-breakpoint
CREATE TABLE "quest_claim" (
	"user_id" text NOT NULL,
	"day" date NOT NULL,
	"rarity" text NOT NULL,
	"claimed_at" timestamp with time zone NOT NULL,
	"coin_reward" integer NOT NULL,
	CONSTRAINT "quest_claim_user_id_day_rarity_pk" PRIMARY KEY("user_id","day","rarity"),
	CONSTRAINT "quest_claim_reward_positive" CHECK ("quest_claim"."coin_reward" > 0)
);
--> statement-breakpoint
ALTER TABLE "quest_activity" ADD CONSTRAINT "quest_activity_user_id_user_id_fk" FOREIGN KEY ("user_id") REFERENCES "public"."user"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "quest_claim" ADD CONSTRAINT "quest_claim_user_id_user_id_fk" FOREIGN KEY ("user_id") REFERENCES "public"."user"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "quest_claim" ADD CONSTRAINT "quest_claim_day_rarity_daily_quest_day_rarity_fk" FOREIGN KEY ("day","rarity") REFERENCES "public"."daily_quest"("day","rarity") ON DELETE no action ON UPDATE no action;