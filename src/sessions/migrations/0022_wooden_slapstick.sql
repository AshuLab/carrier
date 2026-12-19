ALTER TABLE `sessions` ADD `pinned` integer DEFAULT false NOT NULL;--> statement-breakpoint
ALTER TABLE `sessions` ADD `snoozedUntil` integer;--> statement-breakpoint
ALTER TABLE `sessions` ADD `seenAt` integer;