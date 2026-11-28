// Cars screen: use case 5 (view available cars) and
// "mark a prepared car as available" (rule 5).
import { Router } from 'express';
import { pool } from '../db.js';
import { ah } from './ah.js';

const r = Router();

// GET /api/cars?status=available  - every car, optional status filter
r.get('/', ah(async (req, res) => {
  const { status } = req.query;
  const { rows } = await pool.query(
    `SELECT car_id, model, registration, chassis_no, engine_no, colour, status
       FROM car
      WHERE $1::varchar IS NULL OR status = $1
      ORDER BY car_id DESC`,
    [status || null]
  );
  res.json(rows);
}));

// PATCH /api/cars/:id/available - only from 'in preparation' (rule 5)
r.patch('/:id/available', ah(async (req, res) => {
  const { rowCount } = await pool.query(
    `UPDATE car SET status = 'available'
      WHERE car_id = $1 AND status = 'in preparation'`,
    [req.params.id]
  );
  if (rowCount === 0) {
    return res.status(409).json({ error: 'only a car in preparation can be marked available' });
  }
  res.json({ ok: true });
}));

export default r;
