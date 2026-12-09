import { Router } from 'express';
import { pool } from '../db.js';
import { ah } from './ah.js';
const r = Router();

r.get('/', ah(async (req, res) => {
  const { rows } = await pool.query(`SELECT m.repair_id, m.car_part, m.cost, m.owed_to, m.car_id,
    c.model, c.registration FROM maintenance m JOIN car c ON c.car_id = m.car_id ORDER BY m.repair_id DESC`);
  res.json(rows);
}));

r.post('/', ah(async (req, res) => {
  const b = req.body || {};
  await pool.query(`CALL sp_record_maintenance($1::int,$2::varchar,$3::numeric,$4::varchar,$5::numeric,$6::varchar,$7::varchar)`, [b.car_id,b.car_part,b.cost,b.owed_to,b.payment_amount ?? 0,b.payment_mode ?? 'cash',b.reference_no || null]);
  res.status(201).json({ ok: true });
}));

export default r;
