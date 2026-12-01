CREATE TABLE "device_token" (
	"token" text NOT NULL,
	"user_id" text NOT NULL,
	"platform" text DEFAULT 'apns' NOT NULL,
	"environment" text DEFAULT 'development' NOT NULL,
	"created_at" timestamp with time zone DEFAULT now() NOT NULL,
	"last_seen_at" timestamp with time zone DEFAULT now() NOT NULL,
	CONSTRAINT "device_token_token_pk" PRIMARY KEY("token"),
	CONSTRAINT "device_token_token_nonempty" CHECK (length("device_token"."token") BETWEEN 1 AND 256),
	CONSTRAINT "device_token_platform_valid" CHECK ("device_token"."platform" IN ('apns')),
	CONSTRAINT "device_token_environment_valid" CHECK ("device_token"."environment" IN ('development', 'production'))
);
--> statement-breakpoint
ALTER TABLE "device_token" ADD CONSTRAINT "device_token_user_id_user_id_fk" FOREIGN KEY ("user_id") REFERENCES "public"."user"("id") ON DELETE cascade ON UPDATE no action;