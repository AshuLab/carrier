ALTER TABLE `sessions` ADD `creatorTold` integer DEFAULT false NOT NULL;--> statement-breakpoint
-- a session created before the mark existed already had its creator told (a notice), so no later turn of it wakes anyone
UPDATE `sessions` SET `creatorTold` = 1 WHERE `createdBySessionId` IS NOT NULL;
