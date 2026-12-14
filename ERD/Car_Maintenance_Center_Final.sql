-- MySQL dump 10.13  Distrib 8.0.46, for Win64 (x86_64)
--
-- Host: 127.0.0.1    Database: car_maintenance_center_final
-- ------------------------------------------------------
-- Server version	8.0.46

/*!40101 SET @OLD_CHARACTER_SET_CLIENT=@@CHARACTER_SET_CLIENT */;
/*!40101 SET @OLD_CHARACTER_SET_RESULTS=@@CHARACTER_SET_RESULTS */;
/*!40101 SET @OLD_COLLATION_CONNECTION=@@COLLATION_CONNECTION */;
/*!50503 SET NAMES utf8 */;
/*!40103 SET @OLD_TIME_ZONE=@@TIME_ZONE */;
/*!40103 SET TIME_ZONE='+00:00' */;
/*!40014 SET @OLD_UNIQUE_CHECKS=@@UNIQUE_CHECKS, UNIQUE_CHECKS=0 */;
/*!40014 SET @OLD_FOREIGN_KEY_CHECKS=@@FOREIGN_KEY_CHECKS, FOREIGN_KEY_CHECKS=0 */;
/*!40101 SET @OLD_SQL_MODE=@@SQL_MODE, SQL_MODE='NO_AUTO_VALUE_ON_ZERO' */;
/*!40111 SET @OLD_SQL_NOTES=@@SQL_NOTES, SQL_NOTES=0 */;

--
-- Table structure for table `ai_models`
--

DROP TABLE IF EXISTS `ai_models`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `ai_models` (
  `ai_model_id` bigint unsigned NOT NULL AUTO_INCREMENT,
  `model_name` varchar(120) NOT NULL,
  `model_version` varchar(40) NOT NULL,
  `task_type` enum('ENGINE_FAULT_CLASSIFICATION','MAINTENANCE_PREDICTION','OTHER') NOT NULL,
  `dataset_name` varchar(150) DEFAULT NULL,
  `model_artifact_uri` varchar(500) DEFAULT NULL,
  `metrics` json DEFAULT NULL,
  `status` enum('EXPERIMENTAL','VALIDATED','DEPLOYED','RETIRED') NOT NULL DEFAULT 'EXPERIMENTAL',
  `trained_at` datetime DEFAULT NULL,
  `created_at` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`ai_model_id`),
  UNIQUE KEY `uq_ai_model_version` (`model_name`,`model_version`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `ai_predictions`
--

DROP TABLE IF EXISTS `ai_predictions`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `ai_predictions` (
  `ai_prediction_id` bigint unsigned NOT NULL AUTO_INCREMENT,
  `ai_model_id` bigint unsigned NOT NULL,
  `vehicle_id` bigint unsigned DEFAULT NULL,
  `service_order_id` bigint unsigned DEFAULT NULL,
  `prediction_type` enum('ENGINE_FAULT_CLASSIFICATION','MAINTENANCE_PREDICTION','OTHER') NOT NULL,
  `input_features` json NOT NULL,
  `prediction_result` json NOT NULL,
  `confidence` decimal(7,6) DEFAULT NULL,
  `predicted_at` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP,
  `reviewed_by` bigint unsigned DEFAULT NULL,
  `review_status` enum('NOT_REVIEWED','CONFIRMED','REJECTED') NOT NULL DEFAULT 'NOT_REVIEWED',
  PRIMARY KEY (`ai_prediction_id`),
  KEY `idx_ai_predictions_vehicle_date` (`vehicle_id`,`predicted_at`),
  KEY `idx_ai_predictions_order` (`service_order_id`),
  KEY `fk_ai_prediction_model` (`ai_model_id`),
  KEY `fk_ai_prediction_reviewer` (`reviewed_by`),
  CONSTRAINT `fk_ai_prediction_model` FOREIGN KEY (`ai_model_id`) REFERENCES `ai_models` (`ai_model_id`) ON DELETE RESTRICT ON UPDATE CASCADE,
  CONSTRAINT `fk_ai_prediction_order` FOREIGN KEY (`service_order_id`) REFERENCES `service_orders` (`service_order_id`) ON DELETE SET NULL ON UPDATE CASCADE,
  CONSTRAINT `fk_ai_prediction_reviewer` FOREIGN KEY (`reviewed_by`) REFERENCES `users` (`user_id`) ON DELETE SET NULL ON UPDATE CASCADE,
  CONSTRAINT `fk_ai_prediction_vehicle` FOREIGN KEY (`vehicle_id`) REFERENCES `vehicles` (`vehicle_id`) ON DELETE SET NULL ON UPDATE CASCADE,
  CONSTRAINT `chk_ai_confidence` CHECK (((`confidence` is null) or (`confidence` between 0 and 1)))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `appointment_services`
--

DROP TABLE IF EXISTS `appointment_services`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `appointment_services` (
  `appointment_service_id` bigint unsigned NOT NULL AUTO_INCREMENT,
  `appointment_id` bigint unsigned NOT NULL,
  `service_type_id` bigint unsigned NOT NULL,
  `requested_notes` varchar(500) DEFAULT NULL,
  PRIMARY KEY (`appointment_service_id`),
  UNIQUE KEY `uq_appointment_service` (`appointment_id`,`service_type_id`),
  KEY `fk_appointment_services_type` (`service_type_id`),
  CONSTRAINT `fk_appointment_services_appointment` FOREIGN KEY (`appointment_id`) REFERENCES `appointments` (`appointment_id`) ON DELETE CASCADE ON UPDATE CASCADE,
  CONSTRAINT `fk_appointment_services_type` FOREIGN KEY (`service_type_id`) REFERENCES `service_types` (`service_type_id`) ON DELETE RESTRICT ON UPDATE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `appointments`
--

DROP TABLE IF EXISTS `appointments`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `appointments` (
  `appointment_id` bigint unsigned NOT NULL AUTO_INCREMENT,
  `customer_id` bigint unsigned NOT NULL,
  `vehicle_id` bigint unsigned NOT NULL,
  `requested_datetime` datetime NOT NULL,
  `problem_description` text NOT NULL,
  `status` enum('BOOKED','ARRIVED','CANCELLED','NO_SHOW') NOT NULL DEFAULT 'BOOKED',
  `created_by` bigint unsigned DEFAULT NULL,
  `created_at` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP,
  `updated_at` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (`appointment_id`),
  KEY `idx_appointments_datetime_status` (`requested_datetime`,`status`),
  KEY `idx_appointments_customer` (`customer_id`),
  KEY `idx_appointments_vehicle` (`vehicle_id`),
  KEY `fk_appointments_creator` (`created_by`),
  CONSTRAINT `fk_appointments_creator` FOREIGN KEY (`created_by`) REFERENCES `users` (`user_id`) ON DELETE SET NULL ON UPDATE CASCADE,
  CONSTRAINT `fk_appointments_customer` FOREIGN KEY (`customer_id`) REFERENCES `customers` (`customer_id`) ON DELETE RESTRICT ON UPDATE CASCADE,
  CONSTRAINT `fk_appointments_vehicle` FOREIGN KEY (`vehicle_id`) REFERENCES `vehicles` (`vehicle_id`) ON DELETE RESTRICT ON UPDATE CASCADE
) ENGINE=InnoDB AUTO_INCREMENT=2 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `audit_logs`
--

DROP TABLE IF EXISTS `audit_logs`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `audit_logs` (
  `audit_id` bigint unsigned NOT NULL AUTO_INCREMENT,
  `user_id` bigint unsigned DEFAULT NULL,
  `action` varchar(80) NOT NULL,
  `entity_name` varchar(80) NOT NULL,
  `entity_id` varchar(80) DEFAULT NULL,
  `old_values` json DEFAULT NULL,
  `new_values` json DEFAULT NULL,
  `ip_address` varchar(45) DEFAULT NULL,
  `created_at` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`audit_id`),
  KEY `idx_audit_entity` (`entity_name`,`entity_id`),
  KEY `idx_audit_user_date` (`user_id`,`created_at`),
  CONSTRAINT `fk_audit_user` FOREIGN KEY (`user_id`) REFERENCES `users` (`user_id`) ON DELETE SET NULL ON UPDATE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `customers`
--

DROP TABLE IF EXISTS `customers`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `customers` (
  `customer_id` bigint unsigned NOT NULL AUTO_INCREMENT,
  `user_id` bigint unsigned DEFAULT NULL,
  `full_name` varchar(100) NOT NULL,
  `phone` varchar(20) NOT NULL,
  `email` varchar(150) DEFAULT NULL,
  `address` varchar(255) DEFAULT NULL,
  `is_active` tinyint(1) NOT NULL DEFAULT '1',
  `created_at` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP,
  `updated_at` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (`customer_id`),
  UNIQUE KEY `uq_customers_user` (`user_id`),
  UNIQUE KEY `uq_customers_email` (`email`),
  KEY `idx_customers_name` (`full_name`),
  KEY `idx_customers_phone` (`phone`),
  CONSTRAINT `fk_customers_user` FOREIGN KEY (`user_id`) REFERENCES `users` (`user_id`) ON DELETE SET NULL ON UPDATE CASCADE
) ENGINE=InnoDB AUTO_INCREMENT=2 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `employees`
--

DROP TABLE IF EXISTS `employees`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `employees` (
  `employee_id` bigint unsigned NOT NULL AUTO_INCREMENT,
  `user_id` bigint unsigned NOT NULL,
  `full_name` varchar(100) NOT NULL,
  `employee_role` enum('ADMIN','SERVICE_ADVISOR','TECHNICIAN') NOT NULL,
  `specialty` varchar(100) DEFAULT NULL,
  `phone` varchar(20) DEFAULT NULL,
  `email` varchar(150) NOT NULL,
  `hire_date` date DEFAULT NULL,
  `is_active` tinyint(1) NOT NULL DEFAULT '1',
  `created_at` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP,
  `updated_at` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (`employee_id`),
  UNIQUE KEY `uq_employees_user` (`user_id`),
  UNIQUE KEY `uq_employees_email` (`email`),
  KEY `idx_employees_role_active` (`employee_role`,`is_active`),
  CONSTRAINT `fk_employees_user` FOREIGN KEY (`user_id`) REFERENCES `users` (`user_id`) ON DELETE RESTRICT ON UPDATE CASCADE
) ENGINE=InnoDB AUTO_INCREMENT=4 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `invoices`
--

DROP TABLE IF EXISTS `invoices`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `invoices` (
  `invoice_id` bigint unsigned NOT NULL AUTO_INCREMENT,
  `invoice_number` varchar(30) NOT NULL,
  `service_order_id` bigint unsigned NOT NULL,
  `issued_at` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP,
  `services_total` decimal(12,2) NOT NULL DEFAULT '0.00',
  `parts_total` decimal(12,2) NOT NULL DEFAULT '0.00',
  `discount` decimal(12,2) NOT NULL DEFAULT '0.00',
  `total_amount` decimal(12,2) NOT NULL,
  `payment_status` enum('UNPAID','PAID') NOT NULL DEFAULT 'UNPAID',
  `paid_at` datetime DEFAULT NULL,
  `notes` varchar(500) DEFAULT NULL,
  PRIMARY KEY (`invoice_id`),
  UNIQUE KEY `uq_invoice_number` (`invoice_number`),
  UNIQUE KEY `uq_invoice_service_order` (`service_order_id`),
  CONSTRAINT `fk_invoice_order` FOREIGN KEY (`service_order_id`) REFERENCES `service_orders` (`service_order_id`) ON DELETE RESTRICT ON UPDATE CASCADE,
  CONSTRAINT `chk_invoice_amounts` CHECK (((`services_total` >= 0) and (`parts_total` >= 0) and (`discount` >= 0) and (`total_amount` >= 0))),
  CONSTRAINT `chk_invoice_total` CHECK ((`total_amount` = ((`services_total` + `parts_total`) - `discount`)))
) ENGINE=InnoDB AUTO_INCREMENT=2 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `maintenance_reminder_rules`
--

DROP TABLE IF EXISTS `maintenance_reminder_rules`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `maintenance_reminder_rules` (
  `reminder_rule_id` bigint unsigned NOT NULL AUTO_INCREMENT,
  `service_type_id` bigint unsigned NOT NULL,
  `interval_km` int unsigned DEFAULT NULL,
  `interval_days` int unsigned DEFAULT NULL,
  `is_active` tinyint(1) NOT NULL DEFAULT '1',
  `created_by` bigint unsigned DEFAULT NULL,
  `created_at` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP,
  `updated_at` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (`reminder_rule_id`),
  KEY `fk_reminder_rule_service` (`service_type_id`),
  KEY `fk_reminder_rule_creator` (`created_by`),
  CONSTRAINT `fk_reminder_rule_creator` FOREIGN KEY (`created_by`) REFERENCES `employees` (`employee_id`) ON DELETE SET NULL ON UPDATE CASCADE,
  CONSTRAINT `fk_reminder_rule_service` FOREIGN KEY (`service_type_id`) REFERENCES `service_types` (`service_type_id`) ON DELETE RESTRICT ON UPDATE CASCADE,
  CONSTRAINT `chk_reminder_interval` CHECK (((`interval_km` is not null) or (`interval_days` is not null)))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `maintenance_reminders`
--

DROP TABLE IF EXISTS `maintenance_reminders`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `maintenance_reminders` (
  `reminder_id` bigint unsigned NOT NULL AUTO_INCREMENT,
  `vehicle_id` bigint unsigned NOT NULL,
  `customer_id` bigint unsigned NOT NULL,
  `service_type_id` bigint unsigned NOT NULL,
  `due_date` date DEFAULT NULL,
  `due_odometer_km` int unsigned DEFAULT NULL,
  `last_notified_at` datetime DEFAULT NULL,
  `status` enum('PENDING','NOTIFIED','DISMISSED','COMPLETED') NOT NULL DEFAULT 'PENDING',
  `created_at` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`reminder_id`),
  KEY `idx_reminders_customer_status` (`customer_id`,`status`),
  KEY `idx_reminders_vehicle` (`vehicle_id`,`status`),
  KEY `fk_reminders_service` (`service_type_id`),
  CONSTRAINT `fk_reminders_customer` FOREIGN KEY (`customer_id`) REFERENCES `customers` (`customer_id`) ON DELETE RESTRICT ON UPDATE CASCADE,
  CONSTRAINT `fk_reminders_service` FOREIGN KEY (`service_type_id`) REFERENCES `service_types` (`service_type_id`) ON DELETE RESTRICT ON UPDATE CASCADE,
  CONSTRAINT `fk_reminders_vehicle` FOREIGN KEY (`vehicle_id`) REFERENCES `vehicles` (`vehicle_id`) ON DELETE RESTRICT ON UPDATE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `notifications`
--

DROP TABLE IF EXISTS `notifications`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `notifications` (
  `notification_id` bigint unsigned NOT NULL AUTO_INCREMENT,
  `customer_id` bigint unsigned NOT NULL,
  `service_order_id` bigint unsigned DEFAULT NULL,
  `notification_type` enum('STATUS_CHANGED','ESTIMATED_DATE_CHANGED','SERVICE_REMINDER','GENERAL') NOT NULL,
  `message` text NOT NULL,
  `channel` enum('IN_APP','EMAIL','SMS') NOT NULL DEFAULT 'IN_APP',
  `is_read` tinyint(1) NOT NULL DEFAULT '0',
  `created_at` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP,
  `read_at` datetime DEFAULT NULL,
  PRIMARY KEY (`notification_id`),
  KEY `idx_notifications_customer_unread` (`customer_id`,`is_read`,`created_at`),
  KEY `fk_notifications_order` (`service_order_id`),
  CONSTRAINT `fk_notifications_customer` FOREIGN KEY (`customer_id`) REFERENCES `customers` (`customer_id`) ON DELETE RESTRICT ON UPDATE CASCADE,
  CONSTRAINT `fk_notifications_order` FOREIGN KEY (`service_order_id`) REFERENCES `service_orders` (`service_order_id`) ON DELETE SET NULL ON UPDATE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `part_usage`
--

DROP TABLE IF EXISTS `part_usage`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `part_usage` (
  `part_usage_id` bigint unsigned NOT NULL AUTO_INCREMENT,
  `service_order_id` bigint unsigned NOT NULL,
  `part_id` bigint unsigned NOT NULL,
  `requested_by` bigint unsigned NOT NULL,
  `quantity_requested` int unsigned NOT NULL,
  `quantity_used` int unsigned NOT NULL DEFAULT '0',
  `unit_price_charged` decimal(12,2) NOT NULL,
  `status` enum('REQUESTED','AVAILABLE','UNAVAILABLE','USED','CANCELLED') NOT NULL DEFAULT 'REQUESTED',
  `requested_at` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP,
  `fulfilled_at` datetime DEFAULT NULL,
  `used_at` datetime DEFAULT NULL,
  `notes` varchar(500) DEFAULT NULL,
  PRIMARY KEY (`part_usage_id`),
  KEY `idx_part_usage_order` (`service_order_id`),
  KEY `idx_part_usage_part_status` (`part_id`,`status`),
  KEY `fk_part_usage_requester` (`requested_by`),
  CONSTRAINT `fk_part_usage_order` FOREIGN KEY (`service_order_id`) REFERENCES `service_orders` (`service_order_id`) ON DELETE RESTRICT ON UPDATE CASCADE,
  CONSTRAINT `fk_part_usage_part` FOREIGN KEY (`part_id`) REFERENCES `spare_parts` (`part_id`) ON DELETE RESTRICT ON UPDATE CASCADE,
  CONSTRAINT `fk_part_usage_requester` FOREIGN KEY (`requested_by`) REFERENCES `employees` (`employee_id`) ON DELETE RESTRICT ON UPDATE CASCADE,
  CONSTRAINT `chk_part_requested` CHECK ((`quantity_requested` > 0)),
  CONSTRAINT `chk_part_usage_price` CHECK ((`unit_price_charged` >= 0)),
  CONSTRAINT `chk_part_used` CHECK ((`quantity_used` <= `quantity_requested`))
) ENGINE=InnoDB AUTO_INCREMENT=2 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `payments`
--

DROP TABLE IF EXISTS `payments`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `payments` (
  `payment_id` bigint unsigned NOT NULL AUTO_INCREMENT,
  `invoice_id` bigint unsigned NOT NULL,
  `amount` decimal(12,2) NOT NULL,
  `payment_method` enum('CASH','CARD','WALLET','BANK_TRANSFER') NOT NULL,
  `payment_status` enum('PENDING','COMPLETED','FAILED','REFUNDED') NOT NULL DEFAULT 'COMPLETED',
  `transaction_reference` varchar(100) DEFAULT NULL,
  `payment_date` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP,
  `notes` varchar(500) DEFAULT NULL,
  PRIMARY KEY (`payment_id`),
  KEY `idx_payment_invoice` (`invoice_id`),
  KEY `idx_payment_date` (`payment_date`),
  CONSTRAINT `fk_payment_invoice` FOREIGN KEY (`invoice_id`) REFERENCES `invoices` (`invoice_id`) ON DELETE RESTRICT ON UPDATE CASCADE,
  CONSTRAINT `chk_payment_amount` CHECK ((`amount` > 0))
) ENGINE=InnoDB AUTO_INCREMENT=3 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
/*!40101 SET character_set_client = @saved_cs_client */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'ONLY_FULL_GROUP_BY,STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
/*!50003 CREATE*/ /*!50017 DEFINER=CURRENT_USER*/ /*!50003 TRIGGER `trg_payment_after_insert` AFTER INSERT ON `payments` FOR EACH ROW BEGIN
    DECLARE v_paid DECIMAL(12,2);

    SELECT COALESCE(SUM(amount), 0)
    INTO v_paid
    FROM payments
    WHERE invoice_id = NEW.invoice_id
      AND payment_status = 'COMPLETED';

    UPDATE invoices
    SET payment_status =
        IF(v_paid >= total_amount, 'PAID', 'UNPAID'),
        paid_at =
        CASE
            WHEN v_paid >= total_amount
                THEN COALESCE(paid_at, CURRENT_TIMESTAMP)
            ELSE NULL
        END
    WHERE invoice_id = NEW.invoice_id;
END */;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'ONLY_FULL_GROUP_BY,STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
/*!50003 CREATE*/ /*!50017 DEFINER=CURRENT_USER*/ /*!50003 TRIGGER `trg_payment_after_update` AFTER UPDATE ON `payments` FOR EACH ROW BEGIN
    DECLARE v_paid DECIMAL(12,2);

    SELECT COALESCE(SUM(amount), 0)
    INTO v_paid
    FROM payments
    WHERE invoice_id = OLD.invoice_id
      AND payment_status = 'COMPLETED';

    UPDATE invoices
    SET payment_status =
        IF(v_paid >= total_amount, 'PAID', 'UNPAID'),
        paid_at =
        CASE
            WHEN v_paid >= total_amount
                THEN COALESCE(paid_at, CURRENT_TIMESTAMP)
            ELSE NULL
        END
    WHERE invoice_id = OLD.invoice_id;

    IF NEW.invoice_id <> OLD.invoice_id THEN
        SELECT COALESCE(SUM(amount), 0)
        INTO v_paid
        FROM payments
        WHERE invoice_id = NEW.invoice_id
          AND payment_status = 'COMPLETED';

        UPDATE invoices
        SET payment_status =
            IF(v_paid >= total_amount, 'PAID', 'UNPAID'),
            paid_at =
            CASE
                WHEN v_paid >= total_amount
                    THEN COALESCE(paid_at, CURRENT_TIMESTAMP)
                ELSE NULL
            END
        WHERE invoice_id = NEW.invoice_id;
    END IF;
END */;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'ONLY_FULL_GROUP_BY,STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
/*!50003 CREATE*/ /*!50017 DEFINER=CURRENT_USER*/ /*!50003 TRIGGER `trg_payment_after_delete` AFTER DELETE ON `payments` FOR EACH ROW BEGIN
    DECLARE v_paid DECIMAL(12,2);

    SELECT COALESCE(SUM(amount), 0)
    INTO v_paid
    FROM payments
    WHERE invoice_id = OLD.invoice_id
      AND payment_status = 'COMPLETED';

    UPDATE invoices
    SET payment_status =
        IF(v_paid >= total_amount, 'PAID', 'UNPAID'),
        paid_at =
        CASE
            WHEN v_paid >= total_amount
                THEN COALESCE(paid_at, CURRENT_TIMESTAMP)
            ELSE NULL
        END
    WHERE invoice_id = OLD.invoice_id;
END */;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;

--
-- Table structure for table `service_order_items`
--

DROP TABLE IF EXISTS `service_order_items`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `service_order_items` (
  `item_id` bigint unsigned NOT NULL AUTO_INCREMENT,
  `service_order_id` bigint unsigned NOT NULL,
  `service_type_id` bigint unsigned NOT NULL,
  `quantity` decimal(10,2) NOT NULL DEFAULT '1.00',
  `price_charged` decimal(12,2) NOT NULL,
  `labor_minutes` int unsigned DEFAULT NULL,
  `work_notes` text,
  `work_status` enum('PLANNED','IN_PROGRESS','DONE','CANCELLED') NOT NULL DEFAULT 'PLANNED',
  `created_at` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`item_id`),
  KEY `idx_order_items_order` (`service_order_id`),
  KEY `fk_order_items_type` (`service_type_id`),
  CONSTRAINT `fk_order_items_order` FOREIGN KEY (`service_order_id`) REFERENCES `service_orders` (`service_order_id`) ON DELETE RESTRICT ON UPDATE CASCADE,
  CONSTRAINT `fk_order_items_type` FOREIGN KEY (`service_type_id`) REFERENCES `service_types` (`service_type_id`) ON DELETE RESTRICT ON UPDATE CASCADE,
  CONSTRAINT `chk_order_item_price` CHECK ((`price_charged` >= 0)),
  CONSTRAINT `chk_order_item_qty` CHECK ((`quantity` > 0))
) ENGINE=InnoDB AUTO_INCREMENT=2 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `service_orders`
--

DROP TABLE IF EXISTS `service_orders`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `service_orders` (
  `service_order_id` bigint unsigned NOT NULL AUTO_INCREMENT,
  `appointment_id` bigint unsigned DEFAULT NULL,
  `vehicle_id` bigint unsigned NOT NULL,
  `customer_id` bigint unsigned NOT NULL COMMENT 'Customer/owner recorded for this visit',
  `advisor_id` bigint unsigned NOT NULL,
  `received_at` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP,
  `odometer_in_km` int unsigned NOT NULL,
  `reported_problem` text NOT NULL,
  `inspection_findings` text,
  `diagnostic_notes` text,
  `status` enum('PENDING','IN_SERVICE','WAITING_FOR_PARTS','COMPLETED','DELIVERED','CANCELLED') NOT NULL DEFAULT 'PENDING',
  `estimated_cost` decimal(12,2) NOT NULL DEFAULT '0.00',
  `estimate_approved` tinyint(1) DEFAULT NULL COMMENT 'NULL = customer has not decided',
  `estimate_decided_at` datetime DEFAULT NULL,
  `estimated_completion` datetime DEFAULT NULL,
  `completed_at` datetime DEFAULT NULL,
  `delivered_at` datetime DEFAULT NULL,
  `delivered_to` varchar(100) DEFAULT NULL,
  `cancellation_reason` text,
  `final_cost` decimal(12,2) DEFAULT NULL,
  `is_archived` tinyint(1) NOT NULL DEFAULT '0',
  `created_at` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP,
  `updated_at` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (`service_order_id`),
  KEY `idx_orders_status_received` (`status`,`received_at`),
  KEY `idx_orders_customer` (`customer_id`,`received_at`),
  KEY `idx_orders_vehicle` (`vehicle_id`,`received_at`),
  KEY `idx_orders_advisor` (`advisor_id`),
  KEY `idx_orders_due` (`estimated_completion`,`status`),
  KEY `fk_orders_appointment` (`appointment_id`),
  CONSTRAINT `fk_orders_advisor` FOREIGN KEY (`advisor_id`) REFERENCES `employees` (`employee_id`) ON DELETE RESTRICT ON UPDATE CASCADE,
  CONSTRAINT `fk_orders_appointment` FOREIGN KEY (`appointment_id`) REFERENCES `appointments` (`appointment_id`) ON DELETE SET NULL ON UPDATE CASCADE,
  CONSTRAINT `fk_orders_customer` FOREIGN KEY (`customer_id`) REFERENCES `customers` (`customer_id`) ON DELETE RESTRICT ON UPDATE CASCADE,
  CONSTRAINT `fk_orders_vehicle` FOREIGN KEY (`vehicle_id`) REFERENCES `vehicles` (`vehicle_id`) ON DELETE RESTRICT ON UPDATE CASCADE,
  CONSTRAINT `chk_order_estimate` CHECK ((`estimated_cost` >= 0)),
  CONSTRAINT `chk_order_final_cost` CHECK (((`final_cost` is null) or (`final_cost` >= 0)))
) ENGINE=InnoDB AUTO_INCREMENT=2 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `service_types`
--

DROP TABLE IF EXISTS `service_types`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `service_types` (
  `service_type_id` bigint unsigned NOT NULL AUTO_INCREMENT,
  `name` varchar(100) NOT NULL,
  `description` text,
  `standard_price` decimal(12,2) NOT NULL DEFAULT '0.00',
  `estimated_duration_min` int unsigned DEFAULT NULL,
  `interval_km` int unsigned DEFAULT NULL COMMENT 'Optional FR-18 rule',
  `interval_days` int unsigned DEFAULT NULL COMMENT 'Optional FR-18 rule',
  `is_active` tinyint(1) NOT NULL DEFAULT '1',
  `created_at` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP,
  `updated_at` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (`service_type_id`),
  UNIQUE KEY `uq_service_types_name` (`name`),
  CONSTRAINT `chk_service_price` CHECK ((`standard_price` >= 0))
) ENGINE=InnoDB AUTO_INCREMENT=2 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `spare_parts`
--

DROP TABLE IF EXISTS `spare_parts`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `spare_parts` (
  `part_id` bigint unsigned NOT NULL AUTO_INCREMENT,
  `part_number` varchar(50) NOT NULL,
  `name` varchar(100) NOT NULL,
  `description` text,
  `unit_price` decimal(12,2) NOT NULL,
  `quantity_in_stock` int unsigned NOT NULL DEFAULT '0',
  `reorder_level` int unsigned NOT NULL DEFAULT '0',
  `supplier_name` varchar(150) DEFAULT NULL COMMENT 'Informational only; supplier integration is out of scope',
  `is_active` tinyint(1) NOT NULL DEFAULT '1',
  `created_at` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP,
  `updated_at` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (`part_id`),
  UNIQUE KEY `uq_spare_parts_number` (`part_number`),
  KEY `idx_spare_parts_stock` (`quantity_in_stock`,`reorder_level`),
  CONSTRAINT `chk_part_price` CHECK ((`unit_price` >= 0))
) ENGINE=InnoDB AUTO_INCREMENT=2 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `status_history`
--

DROP TABLE IF EXISTS `status_history`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `status_history` (
  `history_id` bigint unsigned NOT NULL AUTO_INCREMENT,
  `service_order_id` bigint unsigned NOT NULL,
  `old_status` enum('PENDING','IN_SERVICE','WAITING_FOR_PARTS','COMPLETED','DELIVERED','CANCELLED') DEFAULT NULL,
  `new_status` enum('PENDING','IN_SERVICE','WAITING_FOR_PARTS','COMPLETED','DELIVERED','CANCELLED') NOT NULL,
  `changed_by` bigint unsigned NOT NULL,
  `changed_at` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP,
  `reason` text,
  PRIMARY KEY (`history_id`),
  KEY `idx_status_history_order_date` (`service_order_id`,`changed_at`),
  KEY `fk_status_history_user` (`changed_by`),
  CONSTRAINT `fk_status_history_order` FOREIGN KEY (`service_order_id`) REFERENCES `service_orders` (`service_order_id`) ON DELETE RESTRICT ON UPDATE CASCADE,
  CONSTRAINT `fk_status_history_user` FOREIGN KEY (`changed_by`) REFERENCES `users` (`user_id`) ON DELETE RESTRICT ON UPDATE CASCADE
) ENGINE=InnoDB AUTO_INCREMENT=2 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `stock_movements`
--

DROP TABLE IF EXISTS `stock_movements`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `stock_movements` (
  `stock_movement_id` bigint unsigned NOT NULL AUTO_INCREMENT,
  `part_id` bigint unsigned NOT NULL,
  `movement_type` enum('OPENING','PURCHASE','USAGE','ADJUSTMENT_IN','ADJUSTMENT_OUT','RETURN') NOT NULL,
  `quantity_change` int NOT NULL COMMENT 'Positive adds stock; negative removes stock',
  `quantity_after` int unsigned NOT NULL,
  `service_order_id` bigint unsigned DEFAULT NULL,
  `part_usage_id` bigint unsigned DEFAULT NULL,
  `performed_by` bigint unsigned DEFAULT NULL,
  `movement_at` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP,
  `notes` varchar(500) DEFAULT NULL,
  PRIMARY KEY (`stock_movement_id`),
  KEY `idx_stock_movements_part_date` (`part_id`,`movement_at`),
  KEY `idx_stock_movements_order` (`service_order_id`),
  KEY `fk_stock_movement_usage` (`part_usage_id`),
  KEY `fk_stock_movement_user` (`performed_by`),
  CONSTRAINT `fk_stock_movement_order` FOREIGN KEY (`service_order_id`) REFERENCES `service_orders` (`service_order_id`) ON DELETE RESTRICT ON UPDATE CASCADE,
  CONSTRAINT `fk_stock_movement_part` FOREIGN KEY (`part_id`) REFERENCES `spare_parts` (`part_id`) ON DELETE RESTRICT ON UPDATE CASCADE,
  CONSTRAINT `fk_stock_movement_usage` FOREIGN KEY (`part_usage_id`) REFERENCES `part_usage` (`part_usage_id`) ON DELETE RESTRICT ON UPDATE CASCADE,
  CONSTRAINT `fk_stock_movement_user` FOREIGN KEY (`performed_by`) REFERENCES `users` (`user_id`) ON DELETE SET NULL ON UPDATE CASCADE,
  CONSTRAINT `chk_stock_movement_nonzero` CHECK ((`quantity_change` <> 0))
) ENGINE=InnoDB AUTO_INCREMENT=3 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `technician_assignments`
--

DROP TABLE IF EXISTS `technician_assignments`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `technician_assignments` (
  `assignment_id` bigint unsigned NOT NULL AUTO_INCREMENT,
  `service_order_id` bigint unsigned NOT NULL,
  `technician_id` bigint unsigned NOT NULL,
  `assigned_by` bigint unsigned NOT NULL,
  `assigned_at` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP,
  `unassigned_at` datetime DEFAULT NULL,
  `assignment_notes` varchar(500) DEFAULT NULL,
  PRIMARY KEY (`assignment_id`),
  KEY `idx_assignments_technician_active` (`technician_id`,`unassigned_at`),
  KEY `idx_assignments_order` (`service_order_id`),
  KEY `fk_assignments_assigned_by` (`assigned_by`),
  CONSTRAINT `fk_assignments_assigned_by` FOREIGN KEY (`assigned_by`) REFERENCES `employees` (`employee_id`) ON DELETE RESTRICT ON UPDATE CASCADE,
  CONSTRAINT `fk_assignments_order` FOREIGN KEY (`service_order_id`) REFERENCES `service_orders` (`service_order_id`) ON DELETE RESTRICT ON UPDATE CASCADE,
  CONSTRAINT `fk_assignments_technician` FOREIGN KEY (`technician_id`) REFERENCES `employees` (`employee_id`) ON DELETE RESTRICT ON UPDATE CASCADE,
  CONSTRAINT `chk_assignment_dates` CHECK (((`unassigned_at` is null) or (`unassigned_at` >= `assigned_at`)))
) ENGINE=InnoDB AUTO_INCREMENT=2 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `users`
--

DROP TABLE IF EXISTS `users`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `users` (
  `user_id` bigint unsigned NOT NULL AUTO_INCREMENT,
  `username` varchar(60) NOT NULL,
  `email` varchar(150) DEFAULT NULL,
  `password_hash` varchar(255) NOT NULL COMMENT 'Store salted password hash; never plaintext',
  `role` enum('ADMIN','SERVICE_ADVISOR','TECHNICIAN','CUSTOMER') NOT NULL,
  `is_active` tinyint(1) NOT NULL DEFAULT '1',
  `last_login_at` datetime DEFAULT NULL,
  `created_at` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP,
  `updated_at` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (`user_id`),
  UNIQUE KEY `uq_users_username` (`username`),
  UNIQUE KEY `uq_users_email` (`email`),
  KEY `idx_users_role_active` (`role`,`is_active`)
) ENGINE=InnoDB AUTO_INCREMENT=17 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Temporary view structure for view `v_low_stock_parts`
--

DROP TABLE IF EXISTS `v_low_stock_parts`;
/*!50001 DROP VIEW IF EXISTS `v_low_stock_parts`*/;
SET @saved_cs_client     = @@character_set_client;
/*!50503 SET character_set_client = utf8mb4 */;
/*!50001 CREATE VIEW `v_low_stock_parts` AS SELECT 
 1 AS `part_id`,
 1 AS `part_number`,
 1 AS `name`,
 1 AS `quantity_in_stock`,
 1 AS `reorder_level`*/;
SET character_set_client = @saved_cs_client;

--
-- Temporary view structure for view `v_overdue_service_orders`
--

DROP TABLE IF EXISTS `v_overdue_service_orders`;
/*!50001 DROP VIEW IF EXISTS `v_overdue_service_orders`*/;
SET @saved_cs_client     = @@character_set_client;
/*!50503 SET character_set_client = utf8mb4 */;
/*!50001 CREATE VIEW `v_overdue_service_orders` AS SELECT 
 1 AS `service_order_id`,
 1 AS `customer_id`,
 1 AS `customer_name`,
 1 AS `vehicle_id`,
 1 AS `plate_number`,
 1 AS `status`,
 1 AS `estimated_completion`*/;
SET character_set_client = @saved_cs_client;

--
-- Temporary view structure for view `v_service_order_financials`
--

DROP TABLE IF EXISTS `v_service_order_financials`;
/*!50001 DROP VIEW IF EXISTS `v_service_order_financials`*/;
SET @saved_cs_client     = @@character_set_client;
/*!50503 SET character_set_client = utf8mb4 */;
/*!50001 CREATE VIEW `v_service_order_financials` AS SELECT 
 1 AS `service_order_id`,
 1 AS `services_total`,
 1 AS `parts_total`*/;
SET character_set_client = @saved_cs_client;

--
-- Table structure for table `vehicle_mileage_history`
--

DROP TABLE IF EXISTS `vehicle_mileage_history`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `vehicle_mileage_history` (
  `mileage_id` bigint unsigned NOT NULL AUTO_INCREMENT,
  `vehicle_id` bigint unsigned NOT NULL,
  `recorded_at` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP,
  `odometer_km` int unsigned NOT NULL,
  `source` enum('SERVICE_INTAKE','CUSTOMER_UPDATE','INSPECTION','OTHER') NOT NULL DEFAULT 'SERVICE_INTAKE',
  `service_order_id` bigint unsigned DEFAULT NULL,
  `recorded_by` bigint unsigned DEFAULT NULL,
  `notes` varchar(255) DEFAULT NULL,
  PRIMARY KEY (`mileage_id`),
  KEY `idx_mileage_vehicle_date` (`vehicle_id`,`recorded_at`),
  KEY `fk_mileage_user` (`recorded_by`),
  KEY `fk_mileage_service_order` (`service_order_id`),
  CONSTRAINT `fk_mileage_service_order` FOREIGN KEY (`service_order_id`) REFERENCES `service_orders` (`service_order_id`) ON DELETE SET NULL ON UPDATE CASCADE,
  CONSTRAINT `fk_mileage_user` FOREIGN KEY (`recorded_by`) REFERENCES `users` (`user_id`) ON DELETE SET NULL ON UPDATE CASCADE,
  CONSTRAINT `fk_mileage_vehicle` FOREIGN KEY (`vehicle_id`) REFERENCES `vehicles` (`vehicle_id`) ON DELETE RESTRICT ON UPDATE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `vehicle_ownership_history`
--

DROP TABLE IF EXISTS `vehicle_ownership_history`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `vehicle_ownership_history` (
  `ownership_id` bigint unsigned NOT NULL AUTO_INCREMENT,
  `vehicle_id` bigint unsigned NOT NULL,
  `customer_id` bigint unsigned NOT NULL,
  `valid_from` datetime NOT NULL,
  `valid_to` datetime DEFAULT NULL,
  `notes` varchar(255) DEFAULT NULL,
  PRIMARY KEY (`ownership_id`),
  KEY `idx_ownership_vehicle_dates` (`vehicle_id`,`valid_from`,`valid_to`),
  KEY `idx_ownership_customer` (`customer_id`),
  CONSTRAINT `fk_ownership_customer` FOREIGN KEY (`customer_id`) REFERENCES `customers` (`customer_id`) ON DELETE RESTRICT ON UPDATE CASCADE,
  CONSTRAINT `fk_ownership_vehicle` FOREIGN KEY (`vehicle_id`) REFERENCES `vehicles` (`vehicle_id`) ON DELETE RESTRICT ON UPDATE CASCADE,
  CONSTRAINT `chk_ownership_dates` CHECK (((`valid_to` is null) or (`valid_to` >= `valid_from`)))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `vehicles`
--

DROP TABLE IF EXISTS `vehicles`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `vehicles` (
  `vehicle_id` bigint unsigned NOT NULL AUTO_INCREMENT,
  `customer_id` bigint unsigned NOT NULL,
  `plate_number` varchar(20) NOT NULL,
  `vin` varchar(17) DEFAULT NULL,
  `make` varchar(50) NOT NULL,
  `model` varchar(50) NOT NULL,
  `model_year` smallint unsigned NOT NULL,
  `current_odometer_km` int unsigned DEFAULT NULL,
  `is_active` tinyint(1) NOT NULL DEFAULT '1',
  `created_at` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP,
  `updated_at` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (`vehicle_id`),
  UNIQUE KEY `uq_vehicles_plate` (`plate_number`),
  UNIQUE KEY `uq_vehicles_vin` (`vin`),
  KEY `idx_vehicles_customer` (`customer_id`),
  KEY `idx_vehicles_make_model` (`make`,`model`),
  CONSTRAINT `fk_vehicles_customer` FOREIGN KEY (`customer_id`) REFERENCES `customers` (`customer_id`) ON DELETE RESTRICT ON UPDATE CASCADE,
  CONSTRAINT `chk_vehicle_year` CHECK ((`model_year` between 1886 and 2100))
) ENGINE=InnoDB AUTO_INCREMENT=2 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `work_logs`
--

DROP TABLE IF EXISTS `work_logs`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `work_logs` (
  `work_log_id` bigint unsigned NOT NULL AUTO_INCREMENT,
  `service_order_id` bigint unsigned NOT NULL,
  `technician_id` bigint unsigned NOT NULL,
  `work_started_at` datetime DEFAULT NULL,
  `work_ended_at` datetime DEFAULT NULL,
  `activity_description` text NOT NULL,
  `diagnostic_result` text,
  `created_at` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`work_log_id`),
  KEY `idx_work_logs_order` (`service_order_id`),
  KEY `idx_work_logs_technician` (`technician_id`),
  CONSTRAINT `fk_work_logs_order` FOREIGN KEY (`service_order_id`) REFERENCES `service_orders` (`service_order_id`) ON DELETE RESTRICT ON UPDATE CASCADE,
  CONSTRAINT `fk_work_logs_technician` FOREIGN KEY (`technician_id`) REFERENCES `employees` (`employee_id`) ON DELETE RESTRICT ON UPDATE CASCADE,
  CONSTRAINT `chk_work_log_dates` CHECK (((`work_ended_at` is null) or (`work_started_at` is null) or (`work_ended_at` >= `work_started_at`)))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Dumping routines for database 'car_maintenance_center_final'
--
/*!50003 DROP PROCEDURE IF EXISTS `sp_adjust_stock` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'ONLY_FULL_GROUP_BY,STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER=CURRENT_USER PROCEDURE `sp_adjust_stock`(
    IN p_part_id BIGINT UNSIGNED,
    IN p_quantity_change INT,
    IN p_performed_by_user_id BIGINT UNSIGNED,
    IN p_notes VARCHAR(500)
)
proc: BEGIN
    DECLARE v_stock BIGINT UNSIGNED;
    DECLARE v_new_stock DECIMAL(20,0);
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    IF p_quantity_change = 0 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Stock adjustment cannot be zero';
    END IF;

    START TRANSACTION;
    SELECT quantity_in_stock INTO v_stock
      FROM spare_parts WHERE part_id = p_part_id FOR UPDATE;

    IF v_stock IS NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Part not found';
    END IF;

    SET v_new_stock = v_stock + p_quantity_change;
    IF v_new_stock < 0 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Stock cannot become negative';
    END IF;

    UPDATE spare_parts SET quantity_in_stock = v_new_stock WHERE part_id = p_part_id;

    INSERT INTO stock_movements
      (part_id, movement_type, quantity_change, quantity_after, performed_by, notes)
    VALUES
      (p_part_id,
       IF(p_quantity_change > 0, 'ADJUSTMENT_IN', 'ADJUSTMENT_OUT'),
       p_quantity_change, v_new_stock, p_performed_by_user_id, p_notes);

    COMMIT;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `sp_change_service_order_status` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'ONLY_FULL_GROUP_BY,STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER=CURRENT_USER PROCEDURE `sp_change_service_order_status`(
    IN p_service_order_id BIGINT UNSIGNED,
    IN p_new_status VARCHAR(30),
    IN p_changed_by_user_id BIGINT UNSIGNED,
    IN p_reason TEXT,
    IN p_delivered_to VARCHAR(100)
)
proc: BEGIN
    DECLARE v_old_status VARCHAR(30);
    DECLARE v_estimate_approved BOOLEAN;
    DECLARE v_has_active_technician INT DEFAULT 0;
    DECLARE v_has_unavailable_part INT DEFAULT 0;
    DECLARE v_has_open_part_request INT DEFAULT 0;
    DECLARE v_has_invoice INT DEFAULT 0;
    DECLARE v_user_role VARCHAR(30);
    DECLARE v_employee_id BIGINT UNSIGNED;
    DECLARE v_employee_role VARCHAR(30);
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    START TRANSACTION;

    SELECT status, estimate_approved
      INTO v_old_status, v_estimate_approved
      FROM service_orders
     WHERE service_order_id = p_service_order_id
     FOR UPDATE;

    IF v_old_status IS NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Service order not found';
    END IF;

    SELECT role INTO v_user_role FROM users
     WHERE user_id = p_changed_by_user_id AND is_active = TRUE;
    IF v_user_role IS NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Active user not found';
    END IF;

    SELECT employee_id, employee_role INTO v_employee_id, v_employee_role FROM employees
     WHERE user_id = p_changed_by_user_id AND is_active = TRUE LIMIT 1;

    IF v_employee_id IS NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'An active employee account is required for this action';
    END IF;

    IF v_user_role <> v_employee_role THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'User role and employee role do not match';
    END IF;

    IF p_new_status NOT IN ('PENDING','IN_SERVICE','WAITING_FOR_PARTS','COMPLETED','DELIVERED','CANCELLED') THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Invalid service order status';
    END IF;

    IF NOT (
       (v_old_status = 'PENDING' AND p_new_status IN ('IN_SERVICE','CANCELLED')) OR
       (v_old_status = 'IN_SERVICE' AND p_new_status IN ('WAITING_FOR_PARTS','COMPLETED','CANCELLED')) OR
       (v_old_status = 'WAITING_FOR_PARTS' AND p_new_status IN ('IN_SERVICE','CANCELLED')) OR
       (v_old_status = 'COMPLETED' AND p_new_status IN ('DELIVERED','IN_SERVICE'))
    ) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Status transition is not allowed';
    END IF;

    -- Role rules follow the SRS transition table.
    IF (p_new_status = 'IN_SERVICE' AND v_employee_role NOT IN ('SERVICE_ADVISOR','TECHNICIAN'))
       OR (p_new_status = 'WAITING_FOR_PARTS' AND v_employee_role NOT IN ('SERVICE_ADVISOR','TECHNICIAN'))
       OR (p_new_status = 'COMPLETED' AND v_employee_role <> 'TECHNICIAN')
       OR (p_new_status IN ('CANCELLED','DELIVERED') AND v_employee_role <> 'SERVICE_ADVISOR')
       OR (v_old_status = 'COMPLETED' AND p_new_status = 'IN_SERVICE' AND v_employee_role <> 'SERVICE_ADVISOR')
       OR (v_old_status = 'PENDING' AND p_new_status = 'CANCELLED' AND v_employee_role <> 'SERVICE_ADVISOR')
       OR (v_old_status = 'IN_SERVICE' AND p_new_status = 'CANCELLED' AND v_employee_role <> 'SERVICE_ADVISOR')
       OR (v_old_status = 'WAITING_FOR_PARTS' AND p_new_status = 'CANCELLED' AND v_employee_role <> 'SERVICE_ADVISOR') THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Your employee role cannot perform this status transition';
    END IF;

    IF p_new_status = 'IN_SERVICE' AND v_old_status = 'PENDING' THEN
        SELECT COUNT(*) INTO v_has_active_technician
          FROM technician_assignments ta
          JOIN employees e ON e.employee_id = ta.technician_id
         WHERE ta.service_order_id = p_service_order_id
           AND ta.unassigned_at IS NULL AND e.is_active = TRUE
           AND e.employee_role = 'TECHNICIAN';
        IF COALESCE(v_estimate_approved, 0) <> 1 OR v_has_active_technician = 0 THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Approval and an active technician assignment are required';
        END IF;
    END IF;

    IF p_new_status = 'WAITING_FOR_PARTS' THEN
        SELECT COUNT(*) INTO v_has_unavailable_part
          FROM part_usage
         WHERE service_order_id = p_service_order_id AND status = 'UNAVAILABLE';
        IF v_has_unavailable_part = 0 THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'At least one unavailable part request is required';
        END IF;
    END IF;

    IF p_new_status = 'IN_SERVICE' AND v_old_status = 'WAITING_FOR_PARTS' THEN
        SELECT COUNT(*) INTO v_has_open_part_request
          FROM part_usage
         WHERE service_order_id = p_service_order_id
           AND status IN ('REQUESTED','UNAVAILABLE');
        IF v_has_open_part_request > 0 THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'All requested parts must be supplied or cancelled first';
        END IF;
    END IF;

    IF p_new_status = 'COMPLETED' THEN
        SELECT COUNT(*) INTO v_has_open_part_request
          FROM part_usage
         WHERE service_order_id = p_service_order_id
           AND status IN ('REQUESTED','AVAILABLE','UNAVAILABLE');
        IF v_has_open_part_request > 0 THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Resolve all part requests before completing the job';
        END IF;
        UPDATE service_orders
           SET completed_at = NOW(),
               final_cost = (SELECT total_value FROM (
                   SELECT COALESCE(SUM(quantity * price_charged),0) AS total_value
                   FROM service_order_items
                   WHERE service_order_id = p_service_order_id AND work_status <> 'CANCELLED'
               ) s) +
               (SELECT parts_value FROM (
                   SELECT COALESCE(SUM(quantity_used * unit_price_charged),0) AS parts_value
                   FROM part_usage
                   WHERE service_order_id = p_service_order_id AND status = 'USED'
               ) p)
         WHERE service_order_id = p_service_order_id;
    END IF;

    IF p_new_status = 'CANCELLED' AND (p_reason IS NULL OR CHAR_LENGTH(TRIM(p_reason)) = 0) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Cancellation reason is required';
    END IF;

    IF p_new_status = 'CANCELLED' AND v_old_status = 'IN_SERVICE'
       AND COALESCE(v_estimate_approved,0) <> 1 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Customer approval is required to cancel an in-service job';
    END IF;

    IF p_new_status = 'IN_SERVICE' AND v_old_status = 'COMPLETED'
       AND (p_reason IS NULL OR CHAR_LENGTH(TRIM(p_reason)) = 0) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'A reason is required for rework';
    END IF;

    IF p_new_status = 'DELIVERED' THEN
        SELECT COUNT(*) INTO v_has_invoice
          FROM invoices WHERE service_order_id = p_service_order_id;
        IF v_has_invoice = 0 OR p_delivered_to IS NULL OR CHAR_LENGTH(TRIM(p_delivered_to)) = 0 THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Invoice and receiver name are required before delivery';
        END IF;
        UPDATE service_orders
           SET delivered_at = NOW(), delivered_to = p_delivered_to
         WHERE service_order_id = p_service_order_id;
    END IF;

    UPDATE service_orders
       SET status = p_new_status,
           cancellation_reason = CASE WHEN p_new_status = 'CANCELLED' THEN p_reason ELSE cancellation_reason END
     WHERE service_order_id = p_service_order_id;

    INSERT INTO status_history
      (service_order_id, old_status, new_status, changed_by, changed_at, reason)
    VALUES
      (p_service_order_id, v_old_status, p_new_status, p_changed_by_user_id, NOW(), p_reason);

    COMMIT;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `sp_use_part` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'ONLY_FULL_GROUP_BY,STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER=CURRENT_USER PROCEDURE `sp_use_part`(
    IN p_part_usage_id BIGINT UNSIGNED,
    IN p_quantity_to_use INT UNSIGNED,
    IN p_performed_by_user_id BIGINT UNSIGNED
)
proc: BEGIN
    DECLARE v_part_id BIGINT UNSIGNED;
    DECLARE v_order_id BIGINT UNSIGNED;
    DECLARE v_requested INT UNSIGNED;
    DECLARE v_already_used INT UNSIGNED;
    DECLARE v_stock INT UNSIGNED;
    DECLARE v_unit_price DECIMAL(12,2);
    DECLARE v_usage_status VARCHAR(20);
    DECLARE v_user_employee_id BIGINT UNSIGNED;
    DECLARE v_new_stock BIGINT UNSIGNED;
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    IF p_quantity_to_use = 0 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Usage quantity must be greater than zero';
    END IF;

    START TRANSACTION;

    SELECT part_id, service_order_id, quantity_requested, quantity_used,
           unit_price_charged, status
      INTO v_part_id, v_order_id, v_requested, v_already_used,
           v_unit_price, v_usage_status
      FROM part_usage
     WHERE part_usage_id = p_part_usage_id
     FOR UPDATE;

    IF v_part_id IS NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Part request not found';
    END IF;

    IF v_usage_status NOT IN ('REQUESTED','AVAILABLE') THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'This part request is not open for issuing';
    END IF;

    IF p_quantity_to_use > (v_requested - v_already_used) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Used quantity exceeds requested quantity';
    END IF;

    SELECT quantity_in_stock INTO v_stock
      FROM spare_parts WHERE part_id = v_part_id FOR UPDATE;

    IF v_stock < p_quantity_to_use THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Insufficient stock';
    END IF;

    SELECT employee_id INTO v_user_employee_id
      FROM employees WHERE user_id = p_performed_by_user_id AND is_active = TRUE LIMIT 1;

    IF v_user_employee_id IS NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Active employee account is required';
    END IF;

    SET v_new_stock = v_stock - p_quantity_to_use;

    UPDATE spare_parts
       SET quantity_in_stock = v_new_stock
     WHERE part_id = v_part_id;

    UPDATE part_usage
       SET quantity_used = quantity_used + p_quantity_to_use,
           status = CASE WHEN quantity_used + p_quantity_to_use = quantity_requested THEN 'USED' ELSE 'AVAILABLE' END,
           fulfilled_at = COALESCE(fulfilled_at, NOW()),
           used_at = NOW()
     WHERE part_usage_id = p_part_usage_id;

    INSERT INTO stock_movements
      (part_id, movement_type, quantity_change, quantity_after, service_order_id,
       part_usage_id, performed_by, movement_at, notes)
    VALUES
      (v_part_id, 'USAGE', -p_quantity_to_use, v_new_stock, v_order_id,
       p_part_usage_id, p_performed_by_user_id, NOW(), 'Part issued to service order');

    COMMIT;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;

--
-- Final view structure for view `v_low_stock_parts`
--

/*!50001 DROP VIEW IF EXISTS `v_low_stock_parts`*/;
/*!50001 SET @saved_cs_client          = @@character_set_client */;
/*!50001 SET @saved_cs_results         = @@character_set_results */;
/*!50001 SET @saved_col_connection     = @@collation_connection */;
/*!50001 SET character_set_client      = utf8mb4 */;
/*!50001 SET character_set_results     = utf8mb4 */;
/*!50001 SET collation_connection      = utf8mb4_0900_ai_ci */;
/*!50001 CREATE ALGORITHM=UNDEFINED */
/*!50013 DEFINER=CURRENT_USER SQL SECURITY DEFINER */
/*!50001 VIEW `v_low_stock_parts` AS select `spare_parts`.`part_id` AS `part_id`,`spare_parts`.`part_number` AS `part_number`,`spare_parts`.`name` AS `name`,`spare_parts`.`quantity_in_stock` AS `quantity_in_stock`,`spare_parts`.`reorder_level` AS `reorder_level` from `spare_parts` where ((`spare_parts`.`is_active` = true) and (`spare_parts`.`quantity_in_stock` <= `spare_parts`.`reorder_level`)) */;
/*!50001 SET character_set_client      = @saved_cs_client */;
/*!50001 SET character_set_results     = @saved_cs_results */;
/*!50001 SET collation_connection      = @saved_col_connection */;

--
-- Final view structure for view `v_overdue_service_orders`
--

/*!50001 DROP VIEW IF EXISTS `v_overdue_service_orders`*/;
/*!50001 SET @saved_cs_client          = @@character_set_client */;
/*!50001 SET @saved_cs_results         = @@character_set_results */;
/*!50001 SET @saved_col_connection     = @@collation_connection */;
/*!50001 SET character_set_client      = utf8mb4 */;
/*!50001 SET character_set_results     = utf8mb4 */;
/*!50001 SET collation_connection      = utf8mb4_0900_ai_ci */;
/*!50001 CREATE ALGORITHM=UNDEFINED */
/*!50013 DEFINER=CURRENT_USER SQL SECURITY DEFINER */
/*!50001 VIEW `v_overdue_service_orders` AS select `so`.`service_order_id` AS `service_order_id`,`so`.`customer_id` AS `customer_id`,`c`.`full_name` AS `customer_name`,`so`.`vehicle_id` AS `vehicle_id`,`v`.`plate_number` AS `plate_number`,`so`.`status` AS `status`,`so`.`estimated_completion` AS `estimated_completion` from ((`service_orders` `so` join `customers` `c` on((`c`.`customer_id` = `so`.`customer_id`))) join `vehicles` `v` on((`v`.`vehicle_id` = `so`.`vehicle_id`))) where ((`so`.`estimated_completion` < now()) and (`so`.`status` not in ('COMPLETED','DELIVERED','CANCELLED'))) */;
/*!50001 SET character_set_client      = @saved_cs_client */;
/*!50001 SET character_set_results     = @saved_cs_results */;
/*!50001 SET collation_connection      = @saved_col_connection */;

--
-- Final view structure for view `v_service_order_financials`
--

/*!50001 DROP VIEW IF EXISTS `v_service_order_financials`*/;
/*!50001 SET @saved_cs_client          = @@character_set_client */;
/*!50001 SET @saved_cs_results         = @@character_set_results */;
/*!50001 SET @saved_col_connection     = @@collation_connection */;
/*!50001 SET character_set_client      = utf8mb4 */;
/*!50001 SET character_set_results     = utf8mb4 */;
/*!50001 SET collation_connection      = utf8mb4_0900_ai_ci */;
/*!50001 CREATE ALGORITHM=UNDEFINED */
/*!50013 DEFINER=CURRENT_USER SQL SECURITY DEFINER */
/*!50001 VIEW `v_service_order_financials` AS select `so`.`service_order_id` AS `service_order_id`,coalesce((select sum((`soi`.`quantity` * `soi`.`price_charged`)) from `service_order_items` `soi` where ((`soi`.`service_order_id` = `so`.`service_order_id`) and (`soi`.`work_status` <> 'CANCELLED'))),0) AS `services_total`,coalesce((select sum((`pu`.`quantity_used` * `pu`.`unit_price_charged`)) from `part_usage` `pu` where ((`pu`.`service_order_id` = `so`.`service_order_id`) and (`pu`.`status` = 'USED'))),0) AS `parts_total` from `service_orders` `so` */;
/*!50001 SET character_set_client      = @saved_cs_client */;
/*!50001 SET character_set_results     = @saved_cs_results */;
/*!50001 SET collation_connection      = @saved_col_connection */;
/*!40103 SET TIME_ZONE=@OLD_TIME_ZONE */;

/*!40101 SET SQL_MODE=@OLD_SQL_MODE */;
/*!40014 SET FOREIGN_KEY_CHECKS=@OLD_FOREIGN_KEY_CHECKS */;
/*!40014 SET UNIQUE_CHECKS=@OLD_UNIQUE_CHECKS */;
/*!40101 SET CHARACTER_SET_CLIENT=@OLD_CHARACTER_SET_CLIENT */;
/*!40101 SET CHARACTER_SET_RESULTS=@OLD_CHARACTER_SET_RESULTS */;
/*!40101 SET COLLATION_CONNECTION=@OLD_COLLATION_CONNECTION */;
/*!40111 SET SQL_NOTES=@OLD_SQL_NOTES */;

-- Dump completed on 2026-12-01  2:44:24
