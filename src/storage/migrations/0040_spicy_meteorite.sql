ALTER TABLE `epics` ADD `quotaBackAt` integer;--> statement-breakpoint
ALTER TABLE `epics` ADD `waitAsked` integer DEFAULT false NOT NULL;