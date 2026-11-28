// Customers (use case 3), sellers (needed by rule 1) and the
// employee list for the sale form. The CNIC expiry trigger
// refuses expired CNICs; that error comes back as a 400.
import { Router } from 'express';
import { pool } from '../db.js';
import { ah } from './ah.js';

const r = Router();

r.get('/customers', ah(async (req, res) => {
  const { rows } = await pool.query(
    `SELECT customer_id, name, cnic, cnic_expiry, address, business_address
       FROM customer ORDER BY name`
  );
  res.json(rows);
}));

r.post('/customers', ah(async (req, res) => {
  const { name, cnic, cnic_expiry, address, business_address } = req.body;
  await pool.query(
    `INSERT INTO customer (name, cnic, cnic_expiry, address, business_address)
     VALUES ($1, $2, $3, $4, $5)`,
    [name, cnic, cnic_expiry, address, business_address || null]
  );
  res.status(201).json({ ok: true });
}));

r.get('/sellers', ah(async (req, res) => {
  const { rows } = await pool.query(
    `SELECT seller_id, name, cnic, cnic_expiry, address, business_address, seller_type
       FROM seller ORDER BY name`
  );
  res.json(rows);
}));

r.post('/sellers', ah(async (req, res) => {
  const { name, cnic, cnic_expiry, address, business_address, seller_type } = req.body;
  await pool.query(
    `INSERT INTO seller (name, cnic, cnic_expiry, address, business_address, seller_type)
     VALUES ($1, $2, $3, $4, $5, $6)`,
    [name, cnic, cnic_expiry, address, business_address || null, seller_type]
  );
  res.status(201).json({ ok: true });
}));

// Employees are seeded with SQL; the app only lists them.
r.get('/employees', ah(async (req, res) => {
  const { rows } = await pool.query(
    `SELECT emp_id, name, department FROM employee ORDER BY name`
  );
  res.json(rows);
}));

export default r;
