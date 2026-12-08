ALTER TABLE `chat_turns` ADD `noCommit` integer;--> statement-breakpoint
ALTER TABLE `chat_turns` ADD `leftOut` text;--> statement-breakpoint
ALTER TABLE `sessions` ADD `forkedFromSessionId` text;--> statement-breakpoint
ALTER TABLE `sessions` ADD `forkedAtEventId` integer;--> statement-breakpoint
ALTER TABLE `sessions` ADD `forkPending` text;