
-- A CHECK only sees the row being written - no clock, no other
-- rows. These rules need CURRENT_DATE or another table, so they
-- are implemented as triggers.
-- ============================================================


-- ------------------------------------------------------------
-- Rule 2: a valid CNIC is required; an expired one is refused.
-- Applies to the seller and the buyer (customer).
-- ------------------------------------------------------------
CREATE OR REPLACE FUNCTION check_cnic_expiry() RETURNS trigger AS $$
BEGIN
    IF NEW.cnic_expiry < CURRENT_DATE THEN
        RAISE EXCEPTION 'CNIC % expired on % - expired CNIC refused',
            NEW.cnic, NEW.cnic_expiry;
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_cnic_customer ON customer;
CREATE TRIGGER trg_cnic_customer
    BEFORE INSERT OR UPDATE ON customer
    FOR EACH ROW EXECUTE FUNCTION check_cnic_expiry();

DROP TRIGGER IF EXISTS trg_cnic_seller ON seller;
CREATE TRIGGER trg_cnic_seller
    BEFORE INSERT OR UPDATE ON seller
    FOR EACH ROW EXECUTE FUNCTION check_cnic_expiry();


-- ------------------------------------------------------------
-- Rule 9 (+ rule 8): every sold car must be transferred within
-- 7 days, so transfer_due_date defaults to sale_date + 7.
-- Rule 8 lets repeat customers be given more time, so an
-- explicitly supplied due date is left untouched.
-- ------------------------------------------------------------
CREATE OR REPLACE FUNCTION set_transfer_due() RETURNS trigger AS $$
BEGIN
    IF NEW.transfer_due_date IS NULL THEN
        NEW.transfer_due_date := NEW.sale_date + 7;
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_transfer_due ON sale;
CREATE TRIGGER trg_transfer_due
    BEFORE INSERT ON sale
    FOR EACH ROW EXECUTE FUNCTION set_transfer_due();


-- ------------------------------------------------------------
-- Rule 12: the showroom may buy back a car it sold earlier,
-- from the same customer, only within 2 months of that sale.
-- "Not been in an accident or badly damaged" has no column in
-- the model, so that part stays a staff judgement - documented,
-- not enforced.
-- ------------------------------------------------------------
CREATE OR REPLACE FUNCTION check_buyback() RETURNS trigger AS $$
DECLARE
    prev_sale   record;
    seller_cnic varchar(50);
BEGIN
    -- most recent completed sale of this car, if one exists
    SELECT s.sale_date, c.cnic AS customer_cnic
      INTO prev_sale
      FROM sale s
      JOIN customer c ON c.customer_id = s.cust_id
     WHERE s.car_id = NEW.car_id
       AND s.sale_status = 'completed'
     ORDER BY s.sale_date DESC
     LIMIT 1;

    -- no previous sale: this is the car's first purchase
    IF NOT FOUND THEN
        RETURN NEW;
    END IF;

    IF NEW.purchase_date > prev_sale.sale_date + INTERVAL '2 months' THEN
        RAISE EXCEPTION 'buy-back refused: sale was on %, more than 2 months before %',
            prev_sale.sale_date, NEW.purchase_date;
    END IF;

    SELECT cnic INTO seller_cnic FROM seller WHERE seller_id = NEW.seller_id;
    IF seller_cnic IS DISTINCT FROM prev_sale.customer_cnic THEN
        RAISE EXCEPTION 'buy-back refused: car must be bought back from the same customer';
    END IF;

    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_buyback ON purchase;
CREATE TRIGGER trg_buyback
    BEFORE INSERT ON purchase
    FOR EACH ROW EXECUTE FUNCTION check_buyback();


-- ------------------------------------------------------------
-- Rule 1/6 (optional, not stated in the doc's schema section):
-- a cheque or pay order is untraceable without its number.
-- Cash may or may not have a bank slip, so it stays optional.
-- ------------------------------------------------------------
ALTER TABLE financial_transaction
    DROP CONSTRAINT IF EXISTS ref_required_for_instrument;

ALTER TABLE financial_transaction
    ADD CONSTRAINT ref_required_for_instrument
    CHECK (payment_mode = 'cash' OR reference_no IS NOT NULL);


-- Additional business-rule triggers
CREATE OR REPLACE FUNCTION validate_transfer_status()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
    IF NEW.transfer_status = 'completed'
       AND NEW.sale_status <> 'completed' THEN
        RAISE EXCEPTION
            'Ownership transfer cannot be completed before the sale is completed.';
    END IF;

    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_validate_transfer_status ON Sale;

CREATE TRIGGER trg_validate_transfer_status
BEFORE INSERT OR UPDATE OF transfer_status, sale_status ON Sale
FOR EACH ROW
EXECUTE FUNCTION validate_transfer_status();


-- =========================================================
-- 2. Validate financial transactions
-- =========================================================
-- Rules enforced:
--   * Purchase payments cannot exceed the purchase price.
--   * Repair payments cannot exceed the maintenance cost.
--   * A token can only be received for a reserved sale.
--   * Total tokens cannot exceed the selling price.
--   * A sale payment can only be recorded for a reserved sale.
--   * A sale payment cannot exceed the outstanding balance.
--   * A token refund can only be recorded after cancellation.
--   * Token refunds must return the full token amount, without deduction.
--
-- NOTE:
-- The procedure that cancels a reservation first changes sale_status to
-- 'cancelled', then inserts the full refund. Both operations occur in one
-- transaction, so a failure rolls back the cancellation as well.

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

            IF v_token_total + NEW.amount > v_sale_price THEN
                RAISE EXCEPTION 'Total token amount cannot exceed the selling price.';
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

DROP TRIGGER IF EXISTS trg_validate_financial_transaction ON financial_transaction;

CREATE TRIGGER trg_validate_financial_transaction
BEFORE INSERT ON financial_transaction
FOR EACH ROW
EXECUTE FUNCTION validate_financial_transaction();


-- =========================================================
-- 3. Prevent changing/deleting historical financial records
-- =========================================================
-- Financial transactions are the audit trail for payments. Correct mistakes
-- by using an explicit reversal/refund workflow rather than silently editing
-- or deleting transaction history.

CREATE OR REPLACE FUNCTION prevent_financial_transaction_change()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
    RAISE EXCEPTION
        'Financial transaction history cannot be updated or deleted.';
END;
$$;

DROP TRIGGER IF EXISTS trg_prevent_financial_transaction_update ON financial_transaction;
DROP TRIGGER IF EXISTS trg_prevent_financial_transaction_delete ON financial_transaction;

CREATE TRIGGER trg_prevent_financial_transaction_update
BEFORE UPDATE ON financial_transaction
FOR EACH ROW
EXECUTE FUNCTION prevent_financial_transaction_change();

CREATE TRIGGER trg_prevent_financial_transaction_delete
BEFORE DELETE ON financial_transaction
FOR EACH ROW
EXECUTE FUNCTION prevent_financial_transaction_change();



CREATE OR REPLACE FUNCTION check_car_can_be_available()
RETURNS trigger
LANGUAGE plpgsql
AS $$
BEGIN
    IF NEW.status = 'available'
       AND NOT EXISTS (
           SELECT 1 FROM purchase p WHERE p.car_id = NEW.car_id
       )
    THEN
        RAISE EXCEPTION 'car % cannot be made available before it has a purchase record',
            NEW.car_id;
    END IF;
    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_car_can_be_available ON car;
CREATE TRIGGER trg_car_can_be_available
    BEFORE INSERT OR UPDATE OF status ON car
    FOR EACH ROW EXECUTE FUNCTION check_car_can_be_available();



CREATE OR REPLACE FUNCTION fn_add_working_days(p_start DATE, p_days INT)
RETURNS DATE LANGUAGE sql IMMUTABLE STRICT AS $$
    SELECT CASE WHEN p_days = 0 THEN p_start ELSE (
        SELECT d::date FROM generate_series(p_start + 1, p_start + (p_days * 2 + 7), interval '1 day') AS g(d)
        WHERE EXTRACT(ISODOW FROM d) BETWEEN 1 AND 5
        ORDER BY d OFFSET GREATEST(p_days - 1, 0) LIMIT 1
    ) END;
$$;

CREATE OR REPLACE FUNCTION fn_payment_due_date(p_sale_date DATE)
RETURNS DATE LANGUAGE sql IMMUTABLE STRICT AS $$
    SELECT fn_add_working_days(p_sale_date, 7);
$$;

-- Validate current seller CNIC at purchase, not only at registration.
CREATE OR REPLACE FUNCTION check_purchase_seller() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM seller WHERE seller_id = NEW.seller_id AND cnic_expiry >= CURRENT_DATE) THEN
        RAISE EXCEPTION 'Seller does not exist or CNIC has expired';
    END IF;
    IF NEW.buying_price <= 0 THEN RAISE EXCEPTION 'Buying price must be positive'; END IF;
    RETURN NEW;
END;
$$;
DROP TRIGGER IF EXISTS trg_purchase_seller ON purchase;
CREATE TRIGGER trg_purchase_seller BEFORE INSERT ON purchase FOR EACH ROW EXECUTE FUNCTION check_purchase_seller();


-- ------------------------------------------------------------
-- Rule 11: records of sold cars are kept after the sale.
-- Cars and sales are never deleted; a deal that falls through
-- is marked 'cancelled' instead (sp_cancel_reservation).
-- To wipe the demo database, re-run 01_schema.sql: DROP TABLE
-- does not fire row triggers.
-- ------------------------------------------------------------
CREATE OR REPLACE FUNCTION prevent_history_delete() RETURNS trigger AS $$
BEGIN
    RAISE EXCEPTION '% records are kept permanently (rule 11) - they cannot be deleted',
        TG_TABLE_NAME;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_keep_car_history ON car;
CREATE TRIGGER trg_keep_car_history
    BEFORE DELETE ON car
    FOR EACH ROW EXECUTE FUNCTION prevent_history_delete();

DROP TRIGGER IF EXISTS trg_keep_sale_history ON sale;
CREATE TRIGGER trg_keep_sale_history
    BEFORE DELETE ON sale
    FOR EACH ROW EXECUTE FUNCTION prevent_history_delete();
