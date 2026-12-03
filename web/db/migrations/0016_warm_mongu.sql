CREATE TABLE "player_event" (
	"id" bigint GENERATED ALWAYS AS IDENTITY (sequence name "player_event_id_seq" INCREMENT BY 1 MINVALUE 1 MAXVALUE 9223372036854775807 START WITH 1 CACHE 1),
	"user_id" text NOT NULL,
	"created_at" timestamp with time zone DEFAULT now() NOT NULL,
	"message" text NOT NULL,
	CONSTRAINT "player_event_message_nonempty" CHECK (length("player_event"."message") > 0)
);
--> statement-breakpoint
ALTER TABLE "player_event" ADD CONSTRAINT "player_event_user_id_user_id_fk" FOREIGN KEY ("user_id") REFERENCES "public"."user"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
CREATE INDEX "player_event_user_created" ON "player_event" USING btree ("user_id","created_at");