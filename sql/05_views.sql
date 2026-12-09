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
