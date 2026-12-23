CREATE TABLE `new_session_drafts` (
	`id` text PRIMARY KEY NOT NULL,
	`text` text DEFAULT '' NOT NULL,
	`files` text,
	`references` text,
	`plan` text NOT NULL,
	`updatedAt` integer NOT NULL
);
--> statement-breakpoint
ALTER TABLE `sessions` ADD `draft` text;