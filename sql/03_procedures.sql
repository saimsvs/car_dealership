-- ============================================================
-- 03_procedures.sql
-- Procedures for the use cases that change more than one table.
-- Each CALL runs as one unit: if any step fails, every step is
-- rolled back, so no half-recorded car is ever left behind.
--
-- Run after 01_schema.sql and 02_triggers.sql:
--   psql "$DIRECT_URL" -v ON_ERROR_STOP=1 -f sql/03_procedures.sql
-- ============================================================


-- ------------------------------------------------------------
-- Use case 1 / Rule 1: record a car purchase, with the seller,
-- price and payment details.
--
-- Writes 3 rows: car -> purchase -> financial_transaction.
-- The seller must already exist (registered separately), so the
-- CNIC expiry trigger has already checked them.
--
-- Checks that fire on their own inside this procedure:
--   - UNIQUE registration / chassis_no / engine_no   (car)
--   - FK seller_id                                   (purchase)
--   - trg_buyback                                    (purchase)
--   - ref_required_for_instrument: cheque / pay_order
--     need a reference_no                            (transaction)
-- ------------------------------------------------------------
CREATE OR REPLACE PROCEDURE sp_record_purchase(
    p_seller_id      INT,
    p_model          VARCHAR(50),
    p_registration   VARCHAR(20),
    p_chassis_no     VARCHAR(30),
    p_engine_no      VARCHAR(30),
    p_colour         VARCHAR(30),
    p_buying_price   NUMERIC(12,2),
    p_payment_mode   VARCHAR(50),                    -- 'cash' | 'cheque' | 'pay_order'
    p_reference_no   VARCHAR(30) DEFAULT NULL,      -- cheque / pay order / bank slip no.
    p_purchase_date  DATE        DEFAULT CURRENT_DATE
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_car_id      INT;
    v_purchase_id INT;
BEGIN
    -- 1. the car; status defaults to 'in preparation' (rule 5)
    INSERT INTO car (model, registration, chassis_no, engine_no, colour)
    VALUES (p_model, p_registration, p_chassis_no, p_engine_no, p_colour)
    RETURNING car_id INTO v_car_id;

    -- 2. the purchase, linking the new car to its seller
    INSERT INTO purchase (purchase_date, buying_price, seller_id, car_id)
    VALUES (p_purchase_date, p_buying_price, p_seller_id, v_car_id)
    RETURNING purchase_id INTO v_purchase_id;

    -- 3. the payment to the seller, for the full buying price
    INSERT INTO financial_transaction
        (dt, amount, payment_mode, reference_no, txn_type, purchase_id)
    VALUES
        (p_purchase_date, p_buying_price, p_payment_mode, p_reference_no,
         'purchase payment', v_purchase_id);
END;
$$;


-- ------------------------------------------------------------
-- Helper: how much the customer has paid on a sale so far.
--   tokens + sale payments - token refunds
-- Used by sp_complete_sale (and later sp_cancel_reservation).
-- COALESCE turns "no transactions yet" (NULL) into 0.
-- ------------------------------------------------------------
CREATE OR REPLACE FUNCTION fn_amount_paid(p_sale_id INT)
RETURNS NUMERIC(12,2)
LANGUAGE sql
STABLE
AS $$
    SELECT COALESCE(SUM(
               CASE txn_type
                   WHEN 'token'        THEN  amount
                   WHEN 'sale payment' THEN  amount
                   WHEN 'token refund' THEN -amount
                   ELSE 0
               END), 0)
      FROM financial_transaction
     WHERE sale_id = p_sale_id;
$$;


-- sp_complete_sale (use case 4, rules 6, 8, 9) is defined in
-- 03b_backend_completion.sql, because it needs payment_due_date.

-- Required by POST /api/sales:
-- CALL sp_reserve_car(car_id, cust_id, emp_id, selling_price,
--                     token_amount, payment_mode, reference_no)
CREATE OR REPLACE PROCEDURE sp_reserve_car(
    p_car_id INT,
    p_cust_id INT,
    p_emp_id INT,
    p_selling_price NUMERIC(12,2),
    p_token_amount NUMERIC(12,2),
    p_payment_mode VARCHAR(50),
    p_reference_no VARCHAR(30) DEFAULT NULL
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_car_status VARCHAR(20);
    v_sale_id INT;
BEGIN
    IF p_selling_price IS NULL OR p_selling_price <= 0 THEN
        RAISE EXCEPTION 'selling price must be greater than zero';
    END IF;
    IF p_token_amount IS NULL OR p_token_amount <= 0 THEN
        RAISE EXCEPTION 'token amount must be greater than zero';
    END IF;
    IF p_token_amount >= p_selling_price THEN
        RAISE EXCEPTION 'token amount must be less than the selling price';
    END IF;
    IF p_payment_mode IS NULL OR p_payment_mode NOT IN ('cash', 'cheque', 'pay_order') THEN
        RAISE EXCEPTION 'invalid payment mode: %', p_payment_mode;
    END IF;
    IF p_payment_mode <> 'cash'
       AND NULLIF(BTRIM(p_reference_no), '') IS NULL THEN
        RAISE EXCEPTION 'reference number is required for cheque and pay order payments';
    END IF;

    -- Lock the car to prevent two simultaneous reservations.
    SELECT status INTO v_car_status
      FROM car WHERE car_id = p_car_id FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'car % does not exist', p_car_id;
    END IF;
    IF v_car_status <> 'available' THEN
        RAISE EXCEPTION 'car % is %, only an available car can be reserved',
            p_car_id, v_car_status;
    END IF;

    IF NOT EXISTS (SELECT 1 FROM customer WHERE customer_id = p_cust_id AND cnic_expiry >= CURRENT_DATE) THEN
        RAISE EXCEPTION 'Customer does not exist or CNIC has expired';
    END IF;

    INSERT INTO sale (
        selling_price, sale_date, sale_status, cust_id, car_id, emp_id
    )
    VALUES (
        p_selling_price, CURRENT_DATE, 'reserved', p_cust_id, p_car_id, p_emp_id
    )
    RETURNING sale_id INTO v_sale_id;

    INSERT INTO financial_transaction (
        dt, amount, payment_mode, reference_no, txn_type, sale_id
    )
    VALUES (
        CURRENT_DATE, p_token_amount, p_payment_mode, p_reference_no,
        'token', v_sale_id
    );

    UPDATE car SET status = 'reserved' WHERE car_id = p_car_id;
END;
$$;


-- Required by POST /api/sales/:id/cancel:
-- CALL sp_cancel_reservation(sale_id, payment_mode, reference_no)
CREATE OR REPLACE PROCEDURE sp_cancel_reservation(
    p_sale_id INT,
    p_payment_mode VARCHAR(50),
    p_reference_no VARCHAR(30) DEFAULT NULL
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_sale sale%ROWTYPE;
    v_token_paid NUMERIC(12,2);
BEGIN
    IF p_payment_mode IS NULL OR p_payment_mode NOT IN ('cash', 'cheque', 'pay_order') THEN
        RAISE EXCEPTION 'invalid payment mode: %', p_payment_mode;
    END IF;

    SELECT * INTO v_sale
      FROM sale WHERE sale_id = p_sale_id FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'sale % does not exist', p_sale_id;
    END IF;
    IF v_sale.sale_status <> 'reserved' THEN
        RAISE EXCEPTION 'sale % is %, only a reserved sale can be cancelled',
            p_sale_id, v_sale.sale_status;
    END IF;

    SELECT COALESCE(SUM(amount), 0) INTO v_token_paid
      FROM financial_transaction
     WHERE sale_id = p_sale_id AND txn_type = 'token';

    UPDATE sale SET sale_status = 'cancelled'
     WHERE sale_id = p_sale_id;

    IF v_token_paid > 0 THEN
        IF p_payment_mode <> 'cash'
           AND NULLIF(BTRIM(p_reference_no), '') IS NULL THEN
            RAISE EXCEPTION 'reference number is required for cheque and pay order refunds';
        END IF;

        INSERT INTO financial_transaction (
            dt, amount, payment_mode, reference_no, txn_type, sale_id
        )
        VALUES (
            CURRENT_DATE, v_token_paid, p_payment_mode, p_reference_no,
            'token refund', p_sale_id
        );
    END IF;

    UPDATE car SET status = 'available'
     WHERE car_id = v_sale.car_id AND status = 'reserved';
END;
$$;

-- Total recorded purchase and maintenance costs for a car.
CREATE OR REPLACE FUNCTION fn_total_car_cost(p_car_id INT)
RETURNS NUMERIC LANGUAGE sql STABLE AS $$
    SELECT COALESCE((SELECT SUM(buying_price) FROM purchase WHERE car_id = p_car_id), 0)
         + COALESCE((SELECT SUM(cost) FROM maintenance WHERE car_id = p_car_id), 0);
$$;
