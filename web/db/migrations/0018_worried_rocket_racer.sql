CREATE TABLE "tutorial_quest_claim" (
	"user_id" text NOT NULL,
	"quest_id" integer NOT NULL,
	"claimed_at" timestamp with time zone NOT NULL,
	"coin_reward" integer NOT NULL,
	CONSTRAINT "tutorial_quest_claim_user_id_quest_id_pk" PRIMARY KEY("user_id","quest_id"),
	CONSTRAINT "tutorial_quest_claim_positive" CHECK ("tutorial_quest_claim"."quest_id" > 0 AND "tutorial_quest_claim"."coin_reward" > 0)
);
--> statement-breakpoint
ALTER TABLE "tutorial_quest_claim" ADD CONSTRAINT "tutorial_quest_claim_user_id_user_id_fk" FOREIGN KEY ("user_id") REFERENCES "public"."user"("id") ON DELETE cascade ON UPDATE no action;