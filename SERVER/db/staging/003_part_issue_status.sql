-- Staging only, after the original schema and 001/002. No shared development use.
-- Use the locked pre-update quantities because MySQL evaluates SET from left to right.
DROP PROCEDURE IF EXISTS sp_use_part;
DELIMITER ;;
CREATE PROCEDURE `sp_use_part`(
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
           status = CASE WHEN v_already_used + p_quantity_to_use = v_requested THEN 'USED' ELSE 'AVAILABLE' END,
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
