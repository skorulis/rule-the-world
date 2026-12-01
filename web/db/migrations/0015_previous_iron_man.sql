CREATE TABLE "user_snapshot" (
	"user_id" text NOT NULL,
	"day" date NOT NULL,
	"visited_count" integer NOT NULL,
	"owned_count" integer NOT NULL,
	"notified_at" timestamp with time zone,
	"created_at" timestamp with time zone DEFAULT now() NOT NULL,
	CONSTRAINT "user_snapshot_user_id_day_pk" PRIMARY KEY("user_id","day"),
	CONSTRAINT "user_snapshot_visited_count_nonnegative" CHECK ("user_snapshot"."visited_count" >= 0),
	CONSTRAINT "user_snapshot_owned_count_nonnegative" CHECK ("user_snapshot"."owned_count" >= 0)
);
--> statement-breakpoint
ALTER TABLE "user_snapshot" ADD CONSTRAINT "user_snapshot_user_id_user_id_fk" FOREIGN KEY ("user_id") REFERENCES "public"."user"("id") ON DELETE cascade ON UPDATE no action;