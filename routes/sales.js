import { Router } from 'express';
import { pool } from '../db.js';
import { ah } from './ah.js';
const r = Router();

r.get('/', ah(async (req, res) => {
  const { rows } = await pool.query(`SELECT s.sale_id, s.car_id, s.cust_id, car.status AS car_status, s.selling_price, s.sale_date, s.sale_status,
    s.payment_due_date, s.transfer_due_date, s.transfer_status,
    c.name AS customer, car.model, car.registration, e.name AS employee,
    fn_amount_paid(s.sale_id) AS paid,
    (s.sale_status = 'reserved' AND s.payment_due_date < CURRENT_DATE) AS payment_overdue,
    (s.sale_status = 'completed' AND s.transfer_status <> 'completed' AND s.transfer_due_date < CURRENT_DATE) AS transfer_overdue
    FROM sale s JOIN customer c ON c.customer_id = s.cust_id
    JOIN car ON car.car_id = s.car_id JOIN employee e ON e.emp_id = s.emp_id
    ORDER BY s.sale_id DESC`);
  res.json(rows);
}));

r.post('/', ah(async (req, res) => {
  const b = req.body || {};
  await pool.query(`CALL sp_reserve_car($1::int,$2::int,$3::int,$4::numeric,$5::numeric,$6::varchar,$7::varchar)`, [b.car_id,b.cust_id,b.emp_id,b.selling_price,b.token_amount,b.payment_mode,b.reference_no || null]);
  res.status(201).json({ ok: true });
}));

r.post('/:id/complete', ah(async (req, res) => {
  const b = req.body || {};
  await pool.query(`CALL sp_complete_sale($1::int,$2::numeric,$3::varchar,$4::varchar)`, [req.params.id,b.amount,b.payment_mode,b.reference_no || null]);
  res.status(200).json({ ok: true });
}));

r.post('/:id/cancel', ah(async (req, res) => {
  const b = req.body || {};
  await pool.query(`CALL sp_cancel_reservation($1::int,$2::varchar,$3::varchar)`, [req.params.id,b.payment_mode,b.reference_no || null]);
  res.status(200).json({ ok: true });
}));

r.post('/:id/extend', ah(async (req, res) => {
  const b = req.body || {};
  await pool.query(`CALL sp_extend_payment_deadline($1::int,$2::date,$3::numeric,$4::varchar,$5::varchar)`, [req.params.id,b.new_due_date,b.additional_token,b.payment_mode,b.reference_no || null]);
  res.status(200).json({ ok: true });
}));

r.patch('/:id/transfer', ah(async (req, res) => {
  const b = req.body || {};
  await pool.query(`CALL sp_record_ownership_transfer($1::int)`, [req.params.id]);
  res.status(200).json({ ok: true });
}));

export default r;
