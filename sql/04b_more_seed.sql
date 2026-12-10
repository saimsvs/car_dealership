-- ============================================================
-- 04b_more_seed.sql - extra demo data, added on top of 04_seed.sql.
-- Run after 04_seed.sql:
--   psql "$DIRECT_URL" -v ON_ERROR_STOP=1 -f sql/04b_more_seed.sql
--
-- Like 04_seed.sql, cars, sales and payments go through the
-- procedures, so every trigger and business rule runs.
-- Running it twice is refused (KHI-106 would already exist).
--
-- Adds: 3 employees, 3 sellers, 5 customers, 8 cars, 5 sales.
--   KHI-106 Yaris      sold to Hamza, transfer completed
--   KHI-107 Wagon R    sold to Mariam, transfer pending
--   KHI-108 BR-V       sold to Bilal (repeat customer), transfer completed
--   KHI-109 Sportage   reserved by Danish
--   KHI-110 Fortuner   reserved by Fatima, then cancelled (token refunded) -> available
--   KHI-111 Swift      available
--   KHI-112 Elantra    available
--   KHI-113 Mira       in preparation, two expenses
-- ============================================================

DO $$
DECLARE
    v_hub     INT;  v_garage INT;  v_omar   INT;
    v_star    INT;  v_rashid INT;
    v_hamza   INT;  v_mariam INT;  v_danish INT;  v_fatima INT;  v_bilal INT;
    v_emp1    INT;  v_emp2   INT;  v_ayesha INT;
    v_car     INT;  v_sale   INT;
BEGIN
    IF EXISTS (SELECT 1 FROM car WHERE registration = 'KHI-106') THEN
        RAISE EXCEPTION 'extra seed already loaded (KHI-106 exists)';
    END IF;
    IF NOT EXISTS (SELECT 1 FROM car WHERE registration = 'KHI-101') THEN
        RAISE EXCEPTION 'run 04_seed.sql first';
    END IF;

    -- existing people from 04_seed.sql
    SELECT seller_id   INTO v_star   FROM seller   WHERE cnic = '42201-4444444-4';
    SELECT seller_id   INTO v_rashid FROM seller   WHERE cnic = '42201-5555555-5';
    SELECT customer_id INTO v_bilal  FROM customer WHERE cnic = '42301-9999999-9';
    SELECT emp_id      INTO v_emp1   FROM employee WHERE cnic = '42101-1111111-1';
    SELECT emp_id      INTO v_emp2   FROM employee WHERE cnic = '42101-2222222-2';

    -- ---------- staff ----------
    INSERT INTO employee (name, cnic, cnic_expiry, address, department) VALUES
        ('Ayesha Siddiqui', '42101-4444444-1', CURRENT_DATE + 1400, 'Gulistan-e-Jauhar, Karachi', 'sales')
        RETURNING emp_id INTO v_ayesha;
    INSERT INTO employee (name, cnic, cnic_expiry, address, department) VALUES
        ('Zeeshan Ali',     '42101-5555555-1', CURRENT_DATE + 1400, 'Malir, Karachi',             'maintenance'),
        ('Nadia Hussain',   '42101-6666666-1', CURRENT_DATE + 1400, 'Federal B Area, Karachi',    'office');

    -- ---------- sellers ----------
    INSERT INTO seller (name, cnic, cnic_expiry, address, business_address, seller_type) VALUES
        ('Karachi Auto Hub', '42201-7777777-1', CURRENT_DATE + 1100, 'Tariq Road, Karachi', 'Tariq Road, Karachi', 'dealer')
        RETURNING seller_id INTO v_hub;
    INSERT INTO seller (name, cnic, cnic_expiry, address, business_address, seller_type) VALUES
        ('Imran Motors Garage', '42201-8888888-1', CURRENT_DATE + 1100, 'Landhi, Karachi', 'Landhi Industrial Area', 'mechanic')
        RETURNING seller_id INTO v_garage;
    INSERT INTO seller (name, cnic, cnic_expiry, address, seller_type) VALUES
        ('Omar Farooq', '42201-9999999-1', CURRENT_DATE + 1100, 'Gulshan-e-Maymar, Karachi', 'customer')
        RETURNING seller_id INTO v_omar;

    -- ---------- customers ----------
    INSERT INTO customer (name, cnic, cnic_expiry, address) VALUES
        ('Hamza Sheikh',  '42301-1212121-2', CURRENT_DATE + 800, 'DHA Phase 6, Karachi')
        RETURNING customer_id INTO v_hamza;
    INSERT INTO customer (name, cnic, cnic_expiry, address) VALUES
        ('Mariam Akhtar', '42301-2323232-3', CURRENT_DATE + 800, 'Gulshan-e-Iqbal, Karachi')
        RETURNING customer_id INTO v_mariam;
    INSERT INTO customer (name, cnic, cnic_expiry, address, business_address) VALUES
        ('Danish Raza',   '42301-3434343-4', CURRENT_DATE + 800, 'Clifton Block 2, Karachi', 'Saddar, Karachi')
        RETURNING customer_id INTO v_danish;
    INSERT INTO customer (name, cnic, cnic_expiry, address) VALUES
        ('Fatima Noor',   '42301-4545454-5', CURRENT_DATE + 800, 'PECHS Block 6, Karachi')
        RETURNING customer_id INTO v_fatima;
    INSERT INTO customer (name, cnic, cnic_expiry, address) VALUES
        ('Kashif Iqbal',  '42301-5656565-6', CURRENT_DATE + 800, 'Korangi, Karachi');

    -- ---------- cars bought by the showroom ----------
    CALL sp_record_purchase(v_hub,    'Toyota Yaris 1.3',     'KHI-106', 'NSP151-0006', '2NR-0006',  'Grey',   3800000, 'pay_order', 'PO-50006',   CURRENT_DATE - 30);
    CALL sp_record_purchase(v_star,   'Suzuki Wagon R VXL',   'KHI-107', 'MH34-0007',   'K10-0007',  'White',  2100000, 'cheque',    'CHQ-60007',  CURRENT_DATE - 28);
    CALL sp_record_purchase(v_hub,    'Honda BR-V i-VTEC',    'KHI-108', 'DG1-0008',    'L15-0008',  'Silver', 4600000, 'pay_order', 'PO-50008',   CURRENT_DATE - 25);
    CALL sp_record_purchase(v_omar,   'Kia Sportage AWD',     'KHI-109', 'QL-0009',     'G4NA-0009', 'Black',  6900000, 'cheque',    'CHQ-60009',  CURRENT_DATE - 18);
    CALL sp_record_purchase(v_hub,    'Toyota Fortuner 2.8',  'KHI-110', 'GUN156-0010', '1GD-0010',  'White', 11500000, 'pay_order', 'PO-50010',   CURRENT_DATE - 16);
    CALL sp_record_purchase(v_garage, 'Suzuki Swift GLX',     'KHI-111', 'ZC83-0011',   'K12-0011',  'Red',    3300000, 'cash',      'SLIP-70011', CURRENT_DATE - 10);
    CALL sp_record_purchase(v_star,   'Hyundai Elantra GLS',  'KHI-112', 'CN7-0012',    'G4NA-0012', 'Blue',   5200000, 'cheque',    'CHQ-60012',  CURRENT_DATE - 9);
    CALL sp_record_purchase(v_garage, 'Daihatsu Mira X',      'KHI-113', 'LA300-0013',  'KF-0013',   'Pink',   1700000, 'cash',      NULL,         CURRENT_DATE - 2);

    -- ---------- reconditioning expenses (only while in preparation) ----------
    SELECT car_id INTO v_car FROM car WHERE registration = 'KHI-106';
    CALL sp_record_maintenance(v_car, 'Full service',             22000, 'Imran Motors Garage', 22000, 'cash', NULL);
    SELECT car_id INTO v_car FROM car WHERE registration = 'KHI-107';
    CALL sp_record_maintenance(v_car, 'AC gas refill',             8000, 'Cool Air Services',    8000, 'cash', NULL);
    SELECT car_id INTO v_car FROM car WHERE registration = 'KHI-108';
    CALL sp_record_maintenance(v_car, 'Brake pads + discs',       35000, 'Rashid Auto Works',   35000, 'cash', NULL);
    CALL sp_record_maintenance(v_car, 'Polish and wax',            9000, 'Shine Car Care',          0, 'cash', NULL);
    SELECT car_id INTO v_car FROM car WHERE registration = 'KHI-109';
    CALL sp_record_maintenance(v_car, 'Dent repair (rear door)',  28000, 'Akram Painter',       28000, 'cash', NULL);
    SELECT car_id INTO v_car FROM car WHERE registration = 'KHI-110';
    CALL sp_record_maintenance(v_car, 'Battery replacement',      45000, 'Exide Battery House', 45000, 'cash', NULL);
    SELECT car_id INTO v_car FROM car WHERE registration = 'KHI-112';
    CALL sp_record_maintenance(v_car, 'Interior detailing',       15000, 'Shine Car Care',      15000, 'cash', NULL);
    SELECT car_id INTO v_car FROM car WHERE registration = 'KHI-113';
    CALL sp_record_maintenance(v_car, 'Engine tune-up',           18000, 'Imran Motors Garage',     0, 'cash', NULL);
    CALL sp_record_maintenance(v_car, 'Seat covers',               7000, 'Auto Fabrics Saddar',  7000, 'cash', NULL);

    -- ---------- prepared cars go on display (KHI-113 stays in preparation) ----------
    FOR v_car IN SELECT car_id FROM car
                  WHERE registration IN ('KHI-106','KHI-107','KHI-108','KHI-109','KHI-110','KHI-111','KHI-112') LOOP
        CALL sp_mark_car_available(v_car);
    END LOOP;

    -- ---------- Hamza buys the Yaris, transfer done ----------
    SELECT car_id INTO v_car FROM car WHERE registration = 'KHI-106';
    CALL sp_reserve_car(v_car, v_hamza, v_ayesha, 4300000, 300000, 'cash', NULL);
    SELECT sale_id INTO v_sale FROM sale WHERE car_id = v_car AND sale_status = 'reserved';
    CALL sp_complete_sale(v_sale, 4000000, 'pay_order', 'PO-80006');
    CALL sp_record_ownership_transfer(v_sale);

    -- ---------- Mariam buys the Wagon R, transfer still pending ----------
    SELECT car_id INTO v_car FROM car WHERE registration = 'KHI-107';
    CALL sp_reserve_car(v_car, v_mariam, v_emp1, 2450000, 100000, 'cash', NULL);
    SELECT sale_id INTO v_sale FROM sale WHERE car_id = v_car AND sale_status = 'reserved';
    CALL sp_complete_sale(v_sale, 2350000, 'cheque', 'CHQ-80007');

    -- ---------- Bilal buys the BR-V, transfer done ----------
    SELECT car_id INTO v_car FROM car WHERE registration = 'KHI-108';
    CALL sp_reserve_car(v_car, v_bilal, v_emp2, 5200000, 250000, 'cheque', 'CHQ-90008');
    SELECT sale_id INTO v_sale FROM sale WHERE car_id = v_car AND sale_status = 'reserved';
    CALL sp_complete_sale(v_sale, 4950000, 'pay_order', 'PO-80008');
    CALL sp_record_ownership_transfer(v_sale);

    -- ---------- Danish reserves the Sportage ----------
    SELECT car_id INTO v_car FROM car WHERE registration = 'KHI-109';
    CALL sp_reserve_car(v_car, v_danish, v_ayesha, 7600000, 400000, 'pay_order', 'PO-90009');

    -- ---------- Fatima reserves the Fortuner, then cancels (rule 10: full refund) ----------
    SELECT car_id INTO v_car FROM car WHERE registration = 'KHI-110';
    CALL sp_reserve_car(v_car, v_fatima, v_emp1, 12500000, 500000, 'cheque', 'CHQ-90010');
    SELECT sale_id INTO v_sale FROM sale WHERE car_id = v_car AND sale_status = 'reserved';
    CALL sp_cancel_reservation(v_sale, 'cheque', 'CHQ-R-90010');

    RAISE NOTICE 'extra seed done: 3 employees, 3 sellers, 5 customers, 8 cars, 5 sales';
END;
$$;
