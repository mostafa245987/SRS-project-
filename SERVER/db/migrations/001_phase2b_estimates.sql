-- Phase 2B additive dev migration: immutable estimate revisions & decisions (FR-06, FR-07).
-- Applied ONLY to car_maintenance_dev; ERD/Car_Maintenance_Center_Final.sql remains untouched.
-- Idempotent (IF NOT EXISTS). Exact parent PK types matched: bigint unsigned.

CREATE TABLE IF NOT EXISTS `estimate_revisions` (
  `revision_id` bigint unsigned NOT NULL AUTO_INCREMENT,
  `service_order_id` bigint unsigned NOT NULL,
  `version_number` int unsigned NOT NULL,
  `version_hash` char(64) NOT NULL,
  `currency` char(3) NOT NULL DEFAULT 'EGP',
  `services_subtotal_cents` bigint unsigned NOT NULL,
  `parts_subtotal_cents` bigint unsigned NOT NULL,
  `total_cents` bigint unsigned NOT NULL,
  `customer_notes` varchar(500) DEFAULT NULL,
  `items_snapshot` json NOT NULL,
  `created_by` bigint unsigned NOT NULL,
  `created_at` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`revision_id`),
  UNIQUE KEY `uq_est_rev_order_version` (`service_order_id`, `version_number`),
  UNIQUE KEY `uq_est_rev_order_rev` (`service_order_id`, `revision_id`),
  KEY `fk_est_rev_creator` (`created_by`),
  CONSTRAINT `fk_est_rev_order`
    FOREIGN KEY (`service_order_id`) REFERENCES `service_orders` (`service_order_id`)
    ON DELETE RESTRICT ON UPDATE CASCADE,
  CONSTRAINT `fk_est_rev_creator`
    FOREIGN KEY (`created_by`) REFERENCES `users` (`user_id`)
    ON DELETE RESTRICT ON UPDATE CASCADE,
  CONSTRAINT `chk_est_rev_version` CHECK (`version_number` >= 1),
  CONSTRAINT `chk_est_rev_total` CHECK (`total_cents` = (`services_subtotal_cents` + `parts_subtotal_cents`)),
  CONSTRAINT `chk_est_rev_max_total` CHECK (`total_cents` <= 999999999999)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

CREATE TABLE IF NOT EXISTS `estimate_decisions` (
  `decision_id` bigint unsigned NOT NULL AUTO_INCREMENT,
  `service_order_id` bigint unsigned NOT NULL,
  `revision_id` bigint unsigned NOT NULL,
  `version_number` int unsigned NOT NULL,
  `decision` enum('APPROVED','DECLINED') NOT NULL,
  `decided_by_user_id` bigint unsigned NOT NULL,
  `decided_by_role` enum('CUSTOMER') NOT NULL DEFAULT 'CUSTOMER',
  `decision_note` varchar(500) DEFAULT NULL,
  `decided_at` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`decision_id`),
  UNIQUE KEY `uq_est_dec_revision` (`revision_id`),
  KEY `idx_est_dec_order_date` (`service_order_id`, `decided_at`),
  KEY `fk_est_dec_user` (`decided_by_user_id`),
  CONSTRAINT `fk_est_dec_order_revision`
    FOREIGN KEY (`service_order_id`, `revision_id`)
    REFERENCES `estimate_revisions` (`service_order_id`, `revision_id`)
    ON DELETE RESTRICT ON UPDATE CASCADE,
  CONSTRAINT `fk_est_dec_user`
    FOREIGN KEY (`decided_by_user_id`) REFERENCES `users` (`user_id`)
    ON DELETE RESTRICT ON UPDATE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
