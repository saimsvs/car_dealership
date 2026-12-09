-- ============================================================
-- 04_seed.sql - demo data for the showroom.
-- Run once on an EMPTY database, after 01, 02, 03 and 03b:
--   psql "$DIRECT_URL" -v ON_ERROR_STOP=1 -f sql/04_seed.sql
--
-- Cars, sales and payments are created through the procedures,
-- so every trigger and business rule runs exactly as it does
-- from the app. Payments cannot be deleted (audit trail), so to
-- start over re-run 01_schema.sql (drops everything), then
-- 02, 03, 03b and this file.
--
-- Resulting state:
--   KHI-101 Corolla  sold to Ali (completed, transfer pending)   -> buy-back demo
--   KHI-102 City     reserved by Ali (repeat customer)           -> extend / complete demo
--   KHI-103 Civic    reserved by Sara                            -> cancel / complete demo
--   KHI-104 Cultus   available
--   KHI-105 Alto     in preparation, one expense                 -> mark available demo
-- ============================================================

DO $$
DECLARE
    v_dealer    INT;  v_mechanic INT;  v_private INT;
    v_ali       INT;  v_sara     INT;  v_bilal    INT;
    v_emp1      INT;  v_emp2     INT;
    v_car       INT;  v_sale     INT;
BEGIN
    IF EXISTS (SELECT 1 FROM car) OR EXISTS (SELECT 1 FROM employee) THEN
        RAISE EXCEPTION 'database already has data - re-run 01_schema.sql first to reset';
    END IF;

    -- ---------- staff (no screen for these; seeded here) ----------
    INSERT INTO employee (name, cnic, cnic_expiry, address, department) VALUES
        ('Usman Khan',   '42101-1111111-1', CURRENT_DATE + 1500, 'Gulshan-e-Iqbal, Karachi', 'sales')
        RETURNING emp_id INTO v_emp1;
    INSERT INTO employee (name, cnic, cnic_expiry, address, department) VALUES
        ('Hina Raza',    '42101-2222222-2', CURRENT_DATE + 1500, 'PECHS, Karachi',           'sales')
        RETURNING emp_id INTO v_emp2;
    INSERT INTO employee (name, cnic, cnic_expiry, address, department) VALUES
        ('Kamran Ahmed', '42101-3333333-3', CURRENT_DATE + 1500, 'Nazimabad, Karachi',       'accounts');

    -- ---------- sellers (rule 1: customer, dealer or mechanic) ----------
    INSERT INTO seller (name, cnic, cnic_expiry, address, business_address, seller_type) VALUES
        ('Star Motors', '42201-4444444-4', CURRENT_DATE + 1200, 'Clifton, Karachi', 'Shahrah-e-Faisal, Karachi', 'dealer')
        RETURNING seller_id INTO v_dealer;
    INSERT INTO seller (name, cnic, cnic_expiry, address, business_address, seller_type) VALUES
        ('Rashid Auto Works', '42201-5555555-5', CURRENT_DATE + 1200, 'Korangi, Karachi', 'Korangi Industrial Area', 'mechanic')
        RETURNING seller_id INTO v_mechanic;
    INSERT INTO seller (name, cnic, cnic_expiry, address, seller_type) VALUES
        ('Faisal Siddiqui', '42201-6666666-6', CURRENT_DATE + 1200, 'DHA Phase 5, Karachi', 'customer')
        RETURNING seller_id INTO v_private;

    -- ---------- customers (use case 3) ----------
    INSERT INTO customer (name, cnic, cnic_expiry, address) VALUES
        ('Ali Hassan',  '42301-7777777-7', CURRENT_DATE + 900, 'Bahadurabad, Karachi')
        RETURNING customer_id INTO v_ali;
    INSERT INTO customer (name, cnic, cnic_expiry, address) VALUES
        ('Sara Malik',  '42301-8888888-8', CURRENT_DATE + 900, 'North Nazimabad, Karachi')
        RETURNING customer_id INTO v_sara;
    INSERT INTO customer (name, cnic, cnic_expiry, address, business_address) VALUES
        ('Bilal Qureshi', '42301-9999999-9', CURRENT_DATE + 900, 'Saddar, Karachi', 'I.I. Chundrigar Road, Karachi')
        RETURNING customer_id INTO v_bilal;

    -- ---------- cars bought by the showroom (use case 1) ----------
    CALL sp_record_purchase(v_dealer,   'Toyota Corolla GLi', 'KHI-101', 'NZE161-0001', '1NZ-0001', 'White',  3200000, 'pay_order', 'PO-50001', CURRENT_DATE - 20);
    CALL sp_record_purchase(v_dealer,   'Honda City 1.3',     'KHI-102', 'GM6-0002',    'L13-0002', 'Silver', 2900000, 'cheque',    'CHQ-60002', CURRENT_DATE - 15);
    CALL sp_record_purchase(v_private,  'Honda Civic Oriel',  'KHI-103', 'FC1-0003',    'L15-0003', 'Black',  5400000, 'cheque',    'CHQ-60003', CURRENT_DATE - 12);
    CALL sp_record_purchase(v_mechanic, 'Suzuki Cultus VXL',  'KHI-104', 'AZF-0004',    'K10-0004', 'Red',    2300000, 'cash',      'SLIP-70004', CURRENT_DATE - 8);
    CALL sp_record_purchase(v_mechanic, 'Suzuki Alto VXR',    'KHI-105', 'HA36-0005',   'R06-0005', 'Blue',   1900000, 'cash',      NULL,        CURRENT_DATE - 3);

    -- ---------- reconditioning expenses (use case 2) - only while in preparation ----------
    SELECT car_id INTO v_car FROM car WHERE registration = 'KHI-101';
    CALL sp_record_maintenance(v_car, 'Full service + oil change', 25000, 'Rashid Auto Works', 25000, 'cash', NULL);
    CALL sp_record_maintenance(v_car, 'Bumper paint',              18000, 'Akram Painter',     0,     'cash', NULL);
    SELECT car_id INTO v_car FROM car WHERE registration = 'KHI-103';
    CALL sp_record_maintenance(v_car, 'Interior detailing',        12000, 'Shine Car Care',    12000, 'cash', NULL);
    SELECT car_id INTO v_car FROM car WHERE registration = 'KHI-105';
    CALL sp_record_maintenance(v_car, 'New tyres (4)',             60000, 'Tyre Point Korangi', 30000, 'cash', NULL);

    -- ---------- prepared cars go on display (rule 5) ----------
    FOR v_car IN SELECT car_id FROM car WHERE registration IN ('KHI-101','KHI-102','KHI-103','KHI-104') LOOP
        CALL sp_mark_car_available(v_car);
    END LOOP;

    -- ---------- Ali buys the Corolla: token, then full payment (rules 7, 8, 9) ----------
    SELECT car_id INTO v_car FROM car WHERE registration = 'KHI-101';
    CALL sp_reserve_car(v_car, v_ali, v_emp1, 3650000, 200000, 'cash', NULL);
    SELECT sale_id INTO v_sale FROM sale WHERE car_id = v_car AND sale_status = 'reserved';
    CALL sp_complete_sale(v_sale, 3450000, 'pay_order', 'PO-80001');

    -- ---------- Ali (now a repeat customer) reserves the City ----------
    SELECT car_id INTO v_car FROM car WHERE registration = 'KHI-102';
    CALL sp_reserve_car(v_car, v_ali, v_emp2, 3250000, 150000, 'cash', NULL);

    -- ---------- Sara reserves the Civic ----------
    SELECT car_id INTO v_car FROM car WHERE registration = 'KHI-103';
    CALL sp_reserve_car(v_car, v_sara, v_emp1, 5900000, 300000, 'cheque', 'CHQ-90003');

    RAISE NOTICE 'seed done: 3 employees, 3 sellers, 3 customers, 5 cars, 3 sales';
END;
$$;
