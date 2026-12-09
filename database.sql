-- ============================================================
-- database.sql - Used Car Dealership Management System
-- CS 341 Database Systems, Fall 2026
--
-- Creates the whole database in one run:
--   1. Tables and constraints     (from sql/01_schema.sql)
--   2. Triggers and functions     (from sql/02_triggers.sql)
--   3. Stored procedures          (from sql/03_procedures.sql,
--                                  sql/03b_backend_completion.sql)
--   4. View                       (from sql/05_views.sql)
-- Sample data is separate: run sql/04_seed.sql afterwards.
--
-- Run:  psql "<connection string>" -v ON_ERROR_STOP=1 -f database.sql
-- WARNING: section 1 drops the tables first, so existing data is lost.
-- ============================================================


-- ============================================================
-- 01_schema.sql
-- ============================================================


-- Drop in reverse dependency order so this file can be re-run cleanly.
-- WARNING: this deletes all rows in these tables.
DROP TABLE IF EXISTS financial_transaction, sale, employee, customer,
                     purchase, seller, maintenance, car CASCADE;

-- ------------------------------------------------------------
-- 4. Car
-- One row per car in the showroom's history.
-- Sections 4.1 / 4.2: no foreign keys - Car is a parent to
-- purchase, maintenance and sale.
-- ------------------------------------------------------------
CREATE TABLE if not EXISTS car (
    car_id       INTEGER       GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    model        VARCHAR(50)   NOT NULL,
    registration VARCHAR(20)   NOT NULL UNIQUE,
    chassis_no   VARCHAR(30)   NOT NULL UNIQUE,
    engine_no    VARCHAR(30)   NOT NULL UNIQUE,
    colour       VARCHAR(30)   NOT NULL,
    status       VARCHAR(20)   NOT NULL DEFAULT 'in preparation'
                               CHECK (status IN ('in preparation',
                                                 'available',
                                                 'reserved',
                                                 'sold'))
);

CREATE table if not EXISTS maintenance (
repair_id INT  GENERATED ALWAYS AS IDENTITY  primary key,
car_part  varchar(50) not null,
cost NUMERIC(12,2) not null,
owed_to varchar(50) not null,
car_id int not null,
foreign key (car_id) references  car(car_id));

CREATE table if not EXISTS seller(
seller_id int GENERATED ALWAYS as IDENTITY primary key,
name varchar(50) not null,
cnic varchar(15) not null,
cnic_expiry date not null,
address varchar(100) not null,
business_address varchar(100),
seller_type varchar(50) not null check (seller_type in ('customer', 'dealer', 'mechanic'))
);

CREATE table if not EXISTS purchase(
purchase_id int GENERATED ALWAYS AS IDENTITY primary key,
purchase_date  date not null,
buying_price NUMERIC(12,2) not null,
seller_id int not null,
car_id  int not null,
foreign key (seller_id) references  seller(seller_id),
foreign key (car_id) references  car(car_id)

);


CREATE table if not EXISTS customer(

customer_id int GENERATED ALWAYS AS IDENTITY primary key,
name varchar(50) not null,
cnic varchar(50) not null,
cnic_expiry date not null,
address varchar(100) not null,
business_address varchar(50) 

);

CREATE table if not EXISTS employee(
emp_id int GENERATED ALWAYS as IDENTITY primary key,
name varchar(50) not null,
cnic varchar(15) not null,
cnic_expiry date not null,
address varchar(100) not null,
department varchar(50) not null
);

CREATE table if not EXISTS sale(
sale_id int GENERATED ALWAYS as IDENTITY primary key,
selling_price NUMERIC(12,2) not null,
sale_date date not null,
sale_status varchar(10) not null default 'reserved' check (sale_status in ('reserved', 'completed', 'cancelled')),
transfer_due_date date,
transfer_status varchar(20) not null default 'pending' check (transfer_status in ('pending', 'in progress', 'completed')),
cust_id int not null references customer(customer_id),
car_id int not null references car(car_id),
emp_id int not null references employee(emp_id)
);

CREATE table if not EXISTS financial_transaction(
    transaction_id int GENERATED ALWAYS AS IDENTITY primary key,
    dt date not null,
    amount NUMERIC(12,2) not null,
    payment_mode varchar(50) not null check (payment_mode in ('cash','cheque','pay_order')),
    reference_no varchar(30),
    txn_type varchar(20) not null check (txn_type in ('purchase payment','repair payment','sale payment','token','token refund')),
    repair_id  
     INT REFERENCES maintenance(repair_id),  
purchase_id INT REFERENCES purchase(purchase_id),   
sale_id     INT REFERENCES sale(sale_id),   
CONSTRAINT one_parent_only
    CHECK (num_nonnulls(repair_id, purchase_id, sale_id) = 1)       
);

-- ============================================================
-- 02_triggers.sql
-- ============================================================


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


-- Rule 9: transfer_due_date (completion date + 7) is set by
-- sp_complete_sale in 03b_backend_completion.sql.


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
--   * Amount must be positive; cheque / pay order needs a reference no.
--   * Purchase payments cannot exceed the purchase price.
--   * Repair payments cannot exceed the maintenance cost.
--   * A token can only be received for a reserved sale.
--   * Tokens plus payments must stay below the selling price while reserved.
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

-- ============================================================
-- 03_procedures.sql
-- ============================================================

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

-- ============================================================
-- 03b_backend_completion.sql
-- ============================================================

-- Run after 01_schema.sql, 02_triggers.sql and 03_procedures.sql.
-- Non-destructive migration; existing rows are preserved.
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

-- validate_financial_transaction() lives in 02_triggers.sql (single definition).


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

-- ============================================================
-- 05_views.sql
-- ============================================================

-- ------------------------------------------------------------
-- 05_views.sql - read-only view used by the Sales and Buy-back screens.
-- Run after 01-04. Safe to re-run (CREATE OR REPLACE, no data change).
-- ------------------------------------------------------------

-- v_sale_summary: one row per sale with the customer, car and
-- employee names, the amount paid so far (fn_amount_paid) and
-- overdue flags for rule 8 (payment) and rule 9 (transfer).
-- Used by the Sales and Buy-back screens.
CREATE OR REPLACE VIEW v_sale_summary AS
SELECT s.sale_id,
       s.car_id,
       s.cust_id,
       car.status            AS car_status,
       s.selling_price,
       s.sale_date,
       s.sale_status,
       s.payment_due_date,
       s.transfer_due_date,
       s.transfer_status,
       c.name                AS customer,
       car.model,
       car.registration,
       e.name                AS employee,
       fn_amount_paid(s.sale_id) AS paid,
       (s.sale_status = 'reserved'
        AND s.payment_due_date < CURRENT_DATE)               AS payment_overdue,
       (s.sale_status = 'completed'
        AND s.transfer_status <> 'completed'
        AND s.transfer_due_date < CURRENT_DATE)              AS transfer_overdue
  FROM sale s
  JOIN customer c ON c.customer_id = s.cust_id
  JOIN car         ON car.car_id   = s.car_id
  JOIN employee e  ON e.emp_id     = s.emp_id;
