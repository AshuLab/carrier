CREATE TABLE `created_elsewhere` (
	`creatorSessionId` text NOT NULL,
	`serverId` text NOT NULL,
	`requestId` text NOT NULL,
	`sessionId` text NOT NULL,
	`title` text NOT NULL,
	`creatorTold` integer DEFAULT false NOT NULL,
	`working` integer DEFAULT true NOT NULL,
	PRIMARY KEY(`creatorSessionId`, `serverId`, `requestId`)
);
--> statement-breakpoint
ALTER TABLE `sessions` ADD `originServerId` text;--> statement-breakpoint
ALTER TABLE `sessions` ADD `originSessionId` text;--> statement-breakpoint
ALTER TABLE `sessions` ADD `originRequestId` text;--> statement-breakpoint
CREATE UNIQUE INDEX `sessions_origin_request` ON `sessions` (`originServerId`,`originSessionId`,`originRequestId`);