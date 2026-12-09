// Customers (use case 3), sellers (needed by rule 1) and the
// employee list for the sale form. Customers and sellers have full
// CRUD: create, list, edit (PUT) and delete (only if unused). The CNIC expiry trigger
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

// Update: edit a customer's details. The CNIC expiry trigger also
// runs on UPDATE, so an expired CNIC is refused here too.
r.put('/customers/:id', ah(async (req, res) => {
  const { name, cnic, cnic_expiry, address, business_address } = req.body;
  const { rowCount } = await pool.query(
    `UPDATE customer
        SET name = $1, cnic = $2, cnic_expiry = $3, address = $4, business_address = $5
      WHERE customer_id = $6`,
    [name, cnic, cnic_expiry, address, business_address || null, req.params.id]
  );
  if (!rowCount) return res.status(404).json({ error: 'Customer not found' });
  res.json({ ok: true });
}));

// Delete: only a customer with no sales. The sale.cust_id foreign key
// refuses the delete otherwise, so sales history is never orphaned.
r.delete('/customers/:id', ah(async (req, res) => {
  try {
    const { rowCount } = await pool.query(
      `DELETE FROM customer WHERE customer_id = $1`, [req.params.id]
    );
    if (!rowCount) return res.status(404).json({ error: 'Customer not found' });
    res.json({ ok: true });
  } catch (e) {
    if (e.code === '23503') {
      return res.status(409).json({ error: 'This customer has sales on record and cannot be deleted' });
    }
    throw e;
  }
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

r.put('/sellers/:id', ah(async (req, res) => {
  const { name, cnic, cnic_expiry, address, business_address, seller_type } = req.body;
  const { rowCount } = await pool.query(
    `UPDATE seller
        SET name = $1, cnic = $2, cnic_expiry = $3, address = $4,
            business_address = $5, seller_type = $6
      WHERE seller_id = $7`,
    [name, cnic, cnic_expiry, address, business_address || null, seller_type, req.params.id]
  );
  if (!rowCount) return res.status(404).json({ error: 'Seller not found' });
  res.json({ ok: true });
}));

// Only a seller with no purchases (purchase.seller_id foreign key).
r.delete('/sellers/:id', ah(async (req, res) => {
  try {
    const { rowCount } = await pool.query(
      `DELETE FROM seller WHERE seller_id = $1`, [req.params.id]
    );
    if (!rowCount) return res.status(404).json({ error: 'Seller not found' });
    res.json({ ok: true });
  } catch (e) {
    if (e.code === '23503') {
      return res.status(409).json({ error: 'This seller has purchases on record and cannot be deleted' });
    }
    throw e;
  }
}));

// Employees are seeded with SQL; the app only lists them.
r.get('/employees', ah(async (req, res) => {
  const { rows } = await pool.query(
    `SELECT emp_id, name, department FROM employee ORDER BY name`
  );
  res.json(rows);
}));

export default r;
