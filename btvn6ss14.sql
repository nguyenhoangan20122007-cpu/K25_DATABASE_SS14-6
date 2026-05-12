-- Xóa thủ tục cũ trước khi khởi tạo lại
DROP PROCEDURE IF EXISTS ProcessEquipmentPurchase;
DELIMITER //

CREATE PROCEDURE ProcessEquipmentPurchase(
    IN p_patient_id INT,
    IN p_product_id INT,
    IN p_quantity INT,
    OUT p_status_message VARCHAR(255)
)
BEGIN
    -- Khai báo các biến cục bộ
    DECLARE v_current_stock INT;
    DECLARE v_unit_price DECIMAL(18,2);
    DECLARE v_wallet_balance DECIMAL(18,2);
    DECLARE v_wallet_status VARCHAR(20);
    DECLARE v_total_cost DECIMAL(18,2);

    -- Khởi tạo cơ chế bắt lỗi hệ thống (Exception Handler)
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        SET p_status_message = 'Lỗi hệ thống: Giao dịch đã bị hoàn tác an toàn.';
    END;

    START TRANSACTION;

        -- 1. Đọc dữ liệu Sản phẩm & Khóa dòng (FOR UPDATE)
        SELECT stock_quantity, unit_price 
        INTO v_current_stock, v_unit_price
        FROM Products 
        WHERE product_id = p_product_id 
        FOR UPDATE;

        -- 2. Kiểm tra nghiệp vụ: Out of stock
        IF p_quantity > v_current_stock THEN
            SET p_status_message = 'Thất bại: Kho không đủ sản phẩm';
            ROLLBACK;
        ELSE
            -- 3. Đọc dữ liệu Ví & Khóa dòng (FOR UPDATE)
            SELECT balance, status 
            INTO v_wallet_balance, v_wallet_status
            FROM Wallets 
            WHERE patient_id = p_patient_id 
            FOR UPDATE;

            -- 4. Kiểm tra nghiệp vụ: Locked Account
            IF v_wallet_status = 'Inactive' THEN
                SET p_status_message = 'Thất bại: Ví đang bị khóa';
                ROLLBACK;
            ELSE
                -- Tính toán tổng tiền
                SET v_total_cost = p_quantity * v_unit_price;

                -- 5. Kiểm tra nghiệp vụ: Insufficient funds
                IF v_total_cost > v_wallet_balance THEN
                    SET p_status_message = 'Thất bại: Số dư ví không đủ';
                    ROLLBACK;
                ELSE
                    -- 6. Thực thi cập nhật dữ liệu khi mọi kiểm tra đều Pass
                    -- Trừ tồn kho
                    UPDATE Products 
                    SET stock_quantity = stock_quantity - p_quantity 
                    WHERE product_id = p_product_id;

                    -- Trừ tiền trong ví
                    UPDATE Wallets 
                    SET balance = balance - v_total_cost 
                    WHERE patient_id = p_patient_id;

                    SET p_status_message = 'Thành công: Đã xử lý đơn hàng';
                    COMMIT;
                END IF;
            END IF;
        END IF;

END //
DELIMITER ;


-- Kịch bản 1: Mua hàng hợp lệ (Kho đủ, Ví hoạt động, Tiền đủ)
CALL ProcessEquipmentPurchase(1, 101, 2, @test_1);
SELECT @test_1 AS Scenario_1_Valid;

-- Kịch bản 2: Lỗi Out of stock (Số lượng mua vượt số lượng trong kho)
CALL ProcessEquipmentPurchase(2, 102, 500, @test_2);
SELECT @test_2 AS Scenario_2_OutOfStock;

-- Kịch bản 3: Lỗi Insufficient funds (Ví đang Active nhưng tiền ít hơn Tổng chi phí)
CALL ProcessEquipmentPurchase(3, 103, 5, @test_3);
SELECT @test_3 AS Scenario_3_InsufficientFunds;

-- Kịch bản 4: Lỗi Locked Account (Trạng thái ví đang là 'Inactive')
CALL ProcessEquipmentPurchase(4, 104, 1, @test_4);
SELECT @test_4 AS Scenario_4_LockedAccount;