import { Router } from 'express';
import { pool } from '../db.js';
import { ah } from './ah.js';
const r = Router();

r.get('/', ah(async (req, res) => {
  const { rows } = await pool.query(`SELECT * FROM v_car_inventory
    WHERE $1::varchar IS NULL OR status = $1 ORDER BY car_id DESC`, [req.query.status || null]);
  res.json(rows);
}));

r.patch('/:id/available', ah(async (req, res) => {
  const b = req.body || {};
  await pool.query(`CALL sp_mark_car_available($1::int)`, [req.params.id]);
  res.status(200).json({ ok: true });
}));

export default r;
