import { Router } from 'express';
import { pool } from '../db.js';
import { ah } from './ah.js';
const r = Router();

r.post('/', ah(async (req, res) => {
  const b = req.body || {};
  await pool.query(`CALL sp_record_purchase($1::int,$2::varchar,$3::varchar,$4::varchar,$5::varchar,$6::varchar,$7::numeric,$8::varchar,$9::varchar,COALESCE($10::date,CURRENT_DATE))`, [b.seller_id,b.model,b.registration,b.chassis_no,b.engine_no,b.colour,b.buying_price,b.payment_mode,b.reference_no || null,b.purchase_date || null]);
  res.status(201).json({ ok: true });
}));

r.post('/buyback', ah(async (req, res) => {
  const b = req.body || {};
  await pool.query(`CALL sp_record_buyback($1::int,$2::int,$3::int,$4::numeric,$5::boolean,$6::varchar,$7::varchar)`, [b.car_id,b.customer_id,b.seller_id,b.buying_price,b.condition_acceptable,b.payment_mode,b.reference_no || null]);
  res.status(201).json({ ok: true });
}));

export default r;
