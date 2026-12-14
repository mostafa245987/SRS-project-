-- Additive idempotent migration for Checkpoints 1 & 2 (leaves ERD/Car_Maintenance_Center_Final.sql untouched)
-- 1. customer_activation_tokens: stores ONLY SHA-256 hashes of single-use, expiring owner provisioning tokens
-- 2. notification_dedup_keys: enforces atomic deduplication for in-app notifications (FR-12 & FR-18)

CREATE TABLE IF NOT EXISTS `customer_activation_tokens` (
  `token_id` bigint unsigned NOT NULL AUTO_INCREMENT,
  `customer_id` bigint unsigned NOT NULL,
  `token_hash` char(64) NOT NULL,
  `created_by` bigint unsigned NOT NULL,
  `expires_at` datetime NOT NULL,
  `consumed_at` datetime DEFAULT NULL,
  `created_at` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`token_id`),
  UNIQUE KEY `uq_activation_token_hash` (`token_hash`),
  KEY `idx_activation_customer` (`customer_id`, `consumed_at`),
  CONSTRAINT `fk_activation_customer` FOREIGN KEY (`customer_id`) REFERENCES `customers` (`customer_id`) ON DELETE CASCADE ON UPDATE CASCADE,
  CONSTRAINT `fk_activation_creator` FOREIGN KEY (`created_by`) REFERENCES `users` (`user_id`) ON DELETE RESTRICT ON UPDATE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

CREATE TABLE IF NOT EXISTS `notification_dedup_keys` (
  `dedup_key` varchar(160) NOT NULL,
  `notification_id` bigint unsigned NOT NULL,
  `created_at` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`dedup_key`),
  KEY `idx_dedup_notification` (`notification_id`),
  CONSTRAINT `fk_dedup_notification` FOREIGN KEY (`notification_id`) REFERENCES `notifications` (`notification_id`) ON DELETE CASCADE ON UPDATE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
