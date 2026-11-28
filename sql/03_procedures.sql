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


-- ------------------------------------------------------------
-- Use case 4 / Rules 6, 8, 9: record a sale with the final
-- price and payment.
--
-- Starts from a sale that is already 'reserved' (the deal was
-- agreed, usually with a token). Records the customer's final
-- payment, and once the car is fully paid for:
--   sale  -> 'completed', transfer due 7 days from today (rule 9)
--   car   -> 'sold'
--
-- The payment must bring the total paid to exactly the selling
-- price; anything short or over is refused and rolled back.
-- ------------------------------------------------------------
CREATE OR REPLACE PROCEDURE sp_complete_sale(
    p_sale_id       INT,
    p_amount        NUMERIC(12,2),
    p_payment_mode  VARCHAR(50),                    -- 'cash' | 'cheque' | 'pay_order' (rule 6)
    p_reference_no  VARCHAR(30) DEFAULT NULL,
    p_payment_date  DATE        DEFAULT CURRENT_DATE
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_sale  sale%ROWTYPE;
    v_paid  NUMERIC(12,2);
BEGIN
    -- 1. load the sale and lock it, so two staff can't complete
    --    the same sale at the same moment
    SELECT * INTO v_sale
      FROM sale
     WHERE sale_id = p_sale_id
       FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'sale % does not exist', p_sale_id;
    END IF;

    IF v_sale.sale_status <> 'reserved' THEN
        RAISE EXCEPTION 'sale % is %, only a reserved sale can be completed',
            p_sale_id, v_sale.sale_status;
    END IF;

    -- 2. record the customer's payment
    INSERT INTO financial_transaction
        (dt, amount, payment_mode, reference_no, txn_type, sale_id)
    VALUES
        (p_payment_date, p_amount, p_payment_mode, p_reference_no,
         'sale payment', p_sale_id);

    -- 3. the total paid (token + this payment) must equal the price
    v_paid := fn_amount_paid(p_sale_id);

    IF v_paid <> v_sale.selling_price THEN
        RAISE EXCEPTION 'sale %: paid % but price is % (difference %)',
            p_sale_id, v_paid, v_sale.selling_price,
            v_sale.selling_price - v_paid;
    END IF;

    -- 4. close the sale; the 7-day transfer clock starts now
    UPDATE sale
       SET sale_status       = 'completed',
           transfer_due_date = p_payment_date + 7
     WHERE sale_id = p_sale_id;

    -- 5. the car leaves stock
    UPDATE car
       SET status = 'sold'
     WHERE car_id = v_sale.car_id;
END;
$$;
