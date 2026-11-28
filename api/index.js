// ------------------------------------------------------------
// api/index.js - the Express app.
//
// Deployed as a single Vercel Function. Routes keep the /api
// prefix because vercel.json rewrites /api/(.*) -> /api
// without stripping the path.
//
// No DDL here: tables come from sql/01_schema.sql + 02_triggers.sql.
// ------------------------------------------------------------
import express from 'express';
import cors from 'cors';
import { pool } from '../db.js';
import { ah } from '../routes/ah.js';
import cars from '../routes/cars.js';
import purchases from '../routes/purchases.js';
import maintenance from '../routes/maintenance.js';
import people from '../routes/people.js';
import sales from '../routes/sales.js';

const app = express();

app.use(express.json());
app.use(
  cors({
    origin: [
      'http://localhost:5173',
      'http://localhost:3000',
      process.env.APP_ORIGIN, // e.g. https://car-dealership.vercel.app
    ].filter(Boolean),
  })
);

// ------------------------------------------------------------
// GET /api/ping - proves GitHub -> Vercel -> Neon end to end.
// ------------------------------------------------------------
app.get(
  '/api/ping',
  ah(async (req, res) => {
    const { rows } = await pool.query('SELECT now() AS db_time, current_database() AS db');
    res.json({ ok: true, ...rows[0] });
  })
);

// ------------------------------------------------------------
// Routers - one per screen (see routes/).
// ------------------------------------------------------------
app.use('/api/cars', cars);
app.use('/api/purchases', purchases);
app.use('/api/maintenance', maintenance);
app.use('/api', people);          // /api/customers, /api/sellers, /api/employees
app.use('/api/sales', sales);

// ------------------------------------------------------------
// Fallbacks
// ------------------------------------------------------------
app.use((req, res) => {
  res.status(404).json({ error: 'not found', path: req.originalUrl });
});

// Postgres error codes -> HTTP codes, so a constraint violation
// is a 400 (bad input) rather than a 500 (server bug).
app.use((err, req, res, next) => {
  const pgCodes = {
    '23505': 409, // unique_violation
    '23503': 400, // foreign_key_violation
    '23514': 400, // check_violation
    '23502': 400, // not_null_violation
    P0001: 400,   // RAISE EXCEPTION from our triggers / procedures
    '22P02': 400, // invalid input (e.g. text where a number is expected)
    '42883': 501, // procedure not written yet (sp_reserve_car, sp_cancel_reservation)
  };
  const status = err.code ? pgCodes[err.code] ?? 500 : 500;
  if (status === 500) console.error(err);
  res.status(status).json({ error: err.message });
});

export default app;
