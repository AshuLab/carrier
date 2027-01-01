ALTER TABLE `chat_turns` ADD `isPersonAway` integer DEFAULT false NOT NULL;--> statement-breakpoint
ALTER TABLE `sessions` ADD `isPersonAway` integer DEFAULT false NOT NULL;