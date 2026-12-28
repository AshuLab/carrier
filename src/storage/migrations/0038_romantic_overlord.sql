CREATE TABLE `answers` (
	`id` integer PRIMARY KEY AUTOINCREMENT NOT NULL,
	`epicId` integer NOT NULL,
	`at` integer NOT NULL,
	`stage` text NOT NULL,
	`round` integer,
	`text` text,
	`option` text,
	`files` text NOT NULL,
	`executionId` text,
	`slot` text,
	`doneAt` integer,
	FOREIGN KEY (`epicId`) REFERENCES `epics`(`id`) ON UPDATE no action ON DELETE no action
);
--> statement-breakpoint
CREATE INDEX `answers_epic` ON `answers` (`epicId`);--> statement-breakpoint
ALTER TABLE `epics` ADD `needsHumanOptions` text;