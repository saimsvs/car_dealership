-- Run after 01_schema.sql, 02_triggers.sql and 03_procedures.sql.
-- Non-destructive migration; existing rows are preserved.
BEGIN;
ALTER TABLE sale ADD COLUMN IF NOT EXISTS payment_due_date DATE;
UPDATE sale SET payment_due_date = fn_payment_due_date(sale_date) WHERE payment_due_date IS NULL;
ALTER TABLE sale ALTER COLUMN payment_due_date SET NOT NULL;
CREATE OR REPLACE FUNCTION set_payment_due() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
    NEW.payment_due_date := fn_payment_due_date(NEW.sale_date);
    RETURN NEW;
END;
$$;
DROP TRIGGER IF EXISTS trg_payment_due ON sale;
CREATE TRIGGER trg_payment_due BEFORE INSERT ON sale FOR EACH ROW EXECUTE FUNCTION set_payment_due();

-- Staff chooses a later date and collects an additional token.
-- No fixed minimum increase or maximum extension was specified in the report.
CREATE OR REPLACE PROCEDURE sp_extend_payment_deadline(
    p_sale_id INT, p_new_due_date DATE, p_additional_token NUMERIC,
    p_payment_mode VARCHAR, p_reference_no VARCHAR DEFAULT NULL
) LANGUAGE plpgsql AS $$
DECLARE v_sale sale%ROWTYPE;
BEGIN
    SELECT * INTO v_sale FROM sale WHERE sale_id = p_sale_id FOR UPDATE;
    IF NOT FOUND OR v_sale.sale_status <> 'reserved' THEN
        RAISE EXCEPTION 'Only a reserved sale can be extended';
    END IF;
    IF NOT EXISTS (SELECT 1 FROM sale WHERE cust_id = v_sale.cust_id AND sale_status = 'completed' AND sale_id <> p_sale_id AND sale_date <= v_sale.sale_date) THEN
        RAISE EXCEPTION 'Extension requires a repeat customer';
    END IF;
    IF CURRENT_DATE > v_sale.payment_due_date OR p_new_due_date IS NULL OR p_new_due_date <= v_sale.payment_due_date THEN
        RAISE EXCEPTION 'Extension must be requested before expiry and provide a later date';
    END IF;
    IF p_additional_token IS NULL OR p_additional_token <= 0 OR fn_amount_paid(p_sale_id) + p_additional_token >= v_sale.selling_price THEN
        RAISE EXCEPTION 'Additional token must be positive and leave a remaining balance';
    END IF;
    INSERT INTO financial_transaction(dt, amount, payment_mode, reference_no, txn_type, sale_id)
    VALUES(CURRENT_DATE, p_additional_token, p_payment_mode, p_reference_no, 'token', p_sale_id);
    UPDATE sale SET payment_due_date = p_new_due_date WHERE sale_id = p_sale_id;
END;
$$;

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

    IF p_payment_date > v_sale.payment_due_date THEN
        RAISE EXCEPTION 'Payment deadline has passed';
    END IF;
    IF p_payment_date < v_sale.sale_date THEN
        RAISE EXCEPTION 'Payment date precedes reservation';
    END IF;
    IF NOT EXISTS (SELECT 1 FROM customer WHERE customer_id = v_sale.cust_id AND cnic_expiry >= CURRENT_DATE) THEN
        RAISE EXCEPTION 'Customer CNIC has expired';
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

CREATE OR REPLACE FUNCTION validate_financial_transaction()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
    v_purchase_price NUMERIC(14,2);
    v_purchase_paid NUMERIC(14,2);

    v_repair_cost NUMERIC(14,2);
    v_repair_paid NUMERIC(14,2);

    v_sale_price NUMERIC(14,2);
    v_sale_status VARCHAR(20);
    v_sale_paid NUMERIC(14,2);
    v_token_total NUMERIC(14,2);
    v_refund_total NUMERIC(14,2);
BEGIN
    IF NEW.amount <= 0 THEN
        RAISE EXCEPTION 'Transaction amount must be positive';
    END IF;
    IF NEW.payment_mode <> 'cash' AND NULLIF(BTRIM(NEW.reference_no), '') IS NULL THEN
        RAISE EXCEPTION 'Payment reference required';
    END IF;
    -- Purchase payment validation
    IF NEW.txn_type = 'purchase payment' THEN
        SELECT buying_price
        INTO v_purchase_price
        FROM Purchase
        WHERE purchase_id = NEW.purchase_id
        FOR UPDATE;

        IF NOT FOUND THEN
            RAISE EXCEPTION 'Purchase record does not exist.';
        END IF;

        SELECT COALESCE(SUM(amount), 0)
        INTO v_purchase_paid
        FROM financial_transaction
        WHERE purchase_id = NEW.purchase_id
          AND txn_type = 'purchase payment';

        IF v_purchase_paid + NEW.amount > v_purchase_price THEN
            RAISE EXCEPTION 'Purchase payment exceeds the purchase price.';
        END IF;
    END IF;

    -- Maintenance payment validation
    IF NEW.txn_type = 'repair payment' THEN
        SELECT cost
        INTO v_repair_cost
        FROM Maintenance
        WHERE repair_id = NEW.repair_id
        FOR UPDATE;

        IF NOT FOUND THEN
            RAISE EXCEPTION 'Maintenance record does not exist.';
        END IF;

        SELECT COALESCE(SUM(amount), 0)
        INTO v_repair_paid
        FROM financial_transaction
        WHERE repair_id = NEW.repair_id
          AND txn_type = 'repair payment';

        IF v_repair_paid + NEW.amount > v_repair_cost THEN
            RAISE EXCEPTION 'Repair payment exceeds the maintenance cost.';
        END IF;
    END IF;

    -- Sale-related transaction validation
    IF NEW.txn_type IN ('sale payment', 'token', 'token refund') THEN
        SELECT selling_price, sale_status
        INTO v_sale_price, v_sale_status
        FROM Sale
        WHERE sale_id = NEW.sale_id
        FOR UPDATE;

        IF NOT FOUND THEN
            RAISE EXCEPTION 'Sale record does not exist.';
        END IF;

        SELECT
            COALESCE(SUM(amount) FILTER (WHERE txn_type IN ('sale payment', 'token')), 0),
            COALESCE(SUM(amount) FILTER (WHERE txn_type = 'token'), 0),
            COALESCE(SUM(amount) FILTER (WHERE txn_type = 'token refund'), 0)
        INTO v_sale_paid, v_token_total, v_refund_total
        FROM financial_transaction
        WHERE sale_id = NEW.sale_id;

        IF NEW.txn_type = 'token' THEN
            IF v_sale_status <> 'reserved' THEN
                RAISE EXCEPTION 'A token can only be received for a reserved sale.';
            END IF;

            IF v_sale_paid + NEW.amount >= v_sale_price THEN
                RAISE EXCEPTION 'Total payments including token must remain below the selling price.';
            END IF;
        ELSIF NEW.txn_type = 'sale payment' THEN
            IF v_sale_status <> 'reserved' THEN
                RAISE EXCEPTION 'Sale payment can only be recorded for a reserved sale.';
            END IF;

            IF v_sale_paid + NEW.amount > v_sale_price THEN
                RAISE EXCEPTION 'Sale payment exceeds the outstanding sale balance.';
            END IF;
        ELSIF NEW.txn_type = 'token refund' THEN
            IF v_sale_status <> 'cancelled' THEN
                RAISE EXCEPTION 'Token refund can only be recorded after sale cancellation.';
            END IF;

            IF v_refund_total > 0 THEN
                RAISE EXCEPTION 'A token refund has already been recorded for this sale.';
            END IF;

            IF v_token_total <= 0 OR NEW.amount <> v_token_total THEN
                RAISE EXCEPTION 'The full token amount must be refunded without deduction.';
            END IF;
        END IF;
    END IF;

    RETURN NEW;
END;
$$;


CREATE OR REPLACE PROCEDURE sp_record_maintenance(
    p_car_id INT, p_car_part VARCHAR, p_cost NUMERIC, p_owed_to VARCHAR,
    p_payment_amount NUMERIC DEFAULT 0, p_payment_mode VARCHAR DEFAULT 'cash', p_reference_no VARCHAR DEFAULT NULL
) LANGUAGE plpgsql AS $$
DECLARE v_repair_id INT; v_status VARCHAR;
BEGIN
    SELECT status INTO v_status FROM car WHERE car_id = p_car_id FOR UPDATE;
    IF NOT FOUND OR v_status <> 'in preparation' THEN RAISE EXCEPTION 'Car must be in preparation'; END IF;
    IF p_cost IS NULL OR p_cost <= 0 OR p_payment_amount IS NULL OR p_payment_amount < 0 OR p_payment_amount > p_cost THEN RAISE EXCEPTION 'Invalid maintenance cost or payment'; END IF;
    INSERT INTO maintenance(car_part,cost,owed_to,car_id) VALUES(p_car_part,p_cost,p_owed_to,p_car_id) RETURNING repair_id INTO v_repair_id;
    IF p_payment_amount > 0 THEN
        INSERT INTO financial_transaction(dt,amount,payment_mode,reference_no,txn_type,repair_id)
        VALUES(CURRENT_DATE,p_payment_amount,p_payment_mode,p_reference_no,'repair payment',v_repair_id);
    END IF;
END;
$$;
CREATE OR REPLACE PROCEDURE sp_mark_car_available(p_car_id INT) LANGUAGE plpgsql AS $$
BEGIN
    UPDATE car SET status = 'available' WHERE car_id = p_car_id AND status = 'in preparation';
    IF NOT FOUND THEN RAISE EXCEPTION 'Car must be in preparation'; END IF;
END;
$$;
CREATE OR REPLACE PROCEDURE sp_record_ownership_transfer(p_sale_id INT) LANGUAGE plpgsql AS $$
BEGIN
    UPDATE sale SET transfer_status = 'completed' WHERE sale_id = p_sale_id AND sale_status = 'completed' AND transfer_status <> 'completed';
    IF NOT FOUND THEN RAISE EXCEPTION 'Sale must be completed and transfer outstanding'; END IF;
END;
$$;
CREATE OR REPLACE PROCEDURE sp_record_buyback(
    p_car_id INT, p_customer_id INT, p_seller_id INT, p_buying_price NUMERIC,
    p_condition_acceptable BOOLEAN, p_payment_mode VARCHAR, p_reference_no VARCHAR DEFAULT NULL
) LANGUAGE plpgsql AS $$
DECLARE v_status VARCHAR; v_sale sale%ROWTYPE; v_purchase_id INT;
BEGIN
    SELECT status INTO v_status FROM car WHERE car_id = p_car_id FOR UPDATE;
    IF NOT FOUND OR v_status <> 'sold' THEN RAISE EXCEPTION 'Only a sold car can be bought back'; END IF;
    IF p_condition_acceptable IS DISTINCT FROM TRUE THEN RAISE EXCEPTION 'Staff must confirm acceptable condition'; END IF;
    IF p_buying_price IS NULL OR p_buying_price <= 0 THEN RAISE EXCEPTION 'Invalid buying price'; END IF;
    SELECT * INTO v_sale FROM sale WHERE car_id = p_car_id AND sale_status = 'completed' ORDER BY sale_date DESC, sale_id DESC LIMIT 1;
    IF NOT FOUND OR v_sale.cust_id IS DISTINCT FROM p_customer_id OR CURRENT_DATE > v_sale.sale_date + INTERVAL '2 months' THEN RAISE EXCEPTION 'Buyback requires the last buyer within two months'; END IF;
    IF NOT EXISTS (SELECT 1 FROM customer c JOIN seller s ON s.cnic = c.cnic WHERE c.customer_id = p_customer_id AND s.seller_id = p_seller_id AND c.cnic_expiry >= CURRENT_DATE AND s.cnic_expiry >= CURRENT_DATE) THEN RAISE EXCEPTION 'Buyer and seller CNIC must match and be valid'; END IF;
    INSERT INTO purchase(purchase_date,buying_price,seller_id,car_id) VALUES(CURRENT_DATE,p_buying_price,p_seller_id,p_car_id) RETURNING purchase_id INTO v_purchase_id;
    INSERT INTO financial_transaction(dt,amount,payment_mode,reference_no,txn_type,purchase_id) VALUES(CURRENT_DATE,p_buying_price,p_payment_mode,p_reference_no,'purchase payment',v_purchase_id);
    UPDATE car SET status = 'in preparation' WHERE car_id = p_car_id;
END;
$$;
-- Preserve historical purchases, but reject duplicate active reservations.
CREATE UNIQUE INDEX IF NOT EXISTS uq_sale_active_car ON sale(car_id) WHERE sale_status = 'reserved';
COMMIT;
