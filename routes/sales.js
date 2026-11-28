// Sales screen: use case 4, tokens and refunds (rule 7),
// ownership transfer (rule 9) and the overdue lists (use case 5).
import { Router } from 'express';
import { pool } from '../db.js';
import { ah } from './ah.js';

const r = Router();

// GET /api/sales - every sale with the amount paid and overdue flags.
// "Overdue payment" uses sale_date + 7 calendar days (simplified
// from rule 8's working days).
r.get('/', ah(async (req, res) => {
  const { rows } = await pool.query(
    `SELECT s.sale_id, s.selling_price, s.sale_date, s.sale_status,
            s.transfer_due_date, s.transfer_status,
            c.name AS customer, car.model, car.registration, e.name AS employee,
            COALESCE((SELECT SUM(CASE t.txn_type
                                   WHEN 'token refund' THEN -t.amount
                                   ELSE t.amount END)
                        FROM financial_transaction t
                       WHERE t.sale_id = s.sale_id), 0) AS paid,
            (s.sale_status = 'reserved'
               AND s.sale_date + 7 < CURRENT_DATE)            AS payment_overdue,
            (s.sale_status = 'completed'
               AND s.transfer_status <> 'completed'
               AND s.transfer_due_date < CURRENT_DATE)        AS transfer_overdue
       FROM sale s
       JOIN customer c ON c.customer_id = s.cust_id
       JOIN car         ON car.car_id   = s.car_id
       JOIN employee e  ON e.emp_id     = s.emp_id
      ORDER BY s.sale_id DESC`
  );
  res.json(rows);
}));

// POST /api/sales - reserve a car with a token (rule 7).
// Calls sp_reserve_car, which is not written yet: until it is,
// Postgres answers "procedure does not exist" and this returns 501.
r.post('/', ah(async (req, res) => {
  const b = req.body;
  await pool.query(
    `CALL sp_reserve_car($1::int, $2::int, $3::int, $4::numeric,
                         $5::numeric, $6::varchar, $7::varchar)`,
    [b.car_id, b.cust_id, b.emp_id, b.selling_price,
     b.token_amount, b.payment_mode, b.reference_no || null]
  );
  res.status(201).json({ ok: true });
}));

// POST /api/sales/:id/complete - final payment (use case 4)
r.post('/:id/complete', ah(async (req, res) => {
  const b = req.body;
  await pool.query(
    `CALL sp_complete_sale($1::int, $2::numeric, $3::varchar, $4::varchar)`,
    [req.params.id, b.amount, b.payment_mode, b.reference_no || null]
  );
  res.json({ ok: true });
}));

// POST /api/sales/:id/cancel - refund the token in full (rule 7).
// sp_cancel_reservation is not written yet (501 until it is).
r.post('/:id/cancel', ah(async (req, res) => {
  const b = req.body;
  await pool.query(
    `CALL sp_cancel_reservation($1::int, $2::varchar, $3::varchar)`,
    [req.params.id, b.payment_mode, b.reference_no || null]
  );
  res.json({ ok: true });
}));

// PATCH /api/sales/:id/transfer - ownership transfer done (rule 9)
r.patch('/:id/transfer', ah(async (req, res) => {
  const { rowCount } = await pool.query(
    `UPDATE sale SET transfer_status = 'completed'
      WHERE sale_id = $1 AND sale_status = 'completed'`,
    [req.params.id]
  );
  if (rowCount === 0) {
    return res.status(409).json({ error: 'only a completed sale can be transferred' });
  }
  res.json({ ok: true });
}));

export default r;
