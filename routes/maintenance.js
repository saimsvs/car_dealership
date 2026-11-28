// Expenses screen: use case 2 (rule 3).
import { Router } from 'express';
import { pool } from '../db.js';
import { ah } from './ah.js';

const r = Router();

// GET /api/maintenance - every expense with its car
r.get('/', ah(async (req, res) => {
  const { rows } = await pool.query(
    `SELECT m.repair_id, m.car_part, m.cost, m.owed_to, m.car_id,
            c.model, c.registration
       FROM maintenance m
       JOIN car c ON c.car_id = m.car_id
      ORDER BY m.repair_id DESC`
  );
  res.json(rows);
}));

// POST /api/maintenance - refused once the car is sold
r.post('/', ah(async (req, res) => {
  const { car_id, car_part, cost, owed_to } = req.body;
  const { rowCount } = await pool.query(
    `INSERT INTO maintenance (car_part, cost, owed_to, car_id)
     SELECT $1, $2, $3, car_id FROM car
      WHERE car_id = $4 AND status <> 'sold'`,
    [car_part, cost, owed_to, car_id]
  );
  if (rowCount === 0) {
    return res.status(400).json({ error: 'car not found or already sold' });
  }
  res.status(201).json({ ok: true });
}));

export default r;
