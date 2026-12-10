# Used Car Dealership Management System

CS 341 Database Systems — Fall 2026
Stack: React (Vite) + Express on Vercel + PostgreSQL on Neon.

---

## Folder structure

```
car_dealership/
├── api/
│   └── index.js          The ONE Vercel function. Mounts routers, errors, CORS.
├── routes/               Route modules imported by api/index.js.
│                         Kept OUT of api/ so Vercel doesn't deploy each
│                         file as a separate function.
│   ├── cars.js           GET /api/cars?status=, PATCH /api/cars/:id/available
│   ├── purchases.js      POST /api/purchases  (CALL sp_record_purchase)
│   ├── maintenance.js    GET/POST /api/maintenance
│   ├── people.js         GET/POST /api/customers, /api/sellers; GET /api/employees
│   └── sales.js          GET/POST /api/sales, POST :id/complete, :id/cancel,
│                         PATCH :id/transfer
├── db.js                 pg Pool (module scope, max 3)
├── server.js             local dev entry: npm run dev
├── sql/
│   ├── 01_schema.sql     8 tables, 54 columns, 9 FKs
│   ├── 02_triggers.sql   CNIC expiry, transfer due date, buy-back rules
│   ├── 03_procedures.sql purchase, reserve, complete, cancel, fn_amount_paid,
│   │                     fn_total_car_cost
│   ├── 03b_backend_completion.sql  payment deadline (rule 8), extend, maintenance,
│   │                     mark available, transfer, buy-back; overrides some of 03
│   ├── 04_seed.sql       demo data (run once on an empty database)
│   ├── 04b_more_seed.sql more demo data (run once, after 04)
│   └── 05_views.sql      v_sale_summary (sale with names, amount paid, overdue flags)
├── index.html            Vite entry page
├── vite.config.js        dev proxy: /api -> localhost:3000
├── src/                  React app (Vite)
│   ├── App.jsx           tab bar for the 5 screens
│   ├── components/ui.jsx shared form fields, messages, badges
│   ├── pages/            Cars, Purchase, Expenses, Customers, Sales
│   ├── lib/              api.js (fetch wrapper), hooks.js
│   └── assets/
├── public/               static files copied as-is by Vite
├── docs/
│   ├── erd/              draw.io / dbdiagram exports
│   ├── wireframes/       Figma exports
│   └── report/           milestone document, PDFs
├── .env                  real credentials (gitignored)
├── .env.example          template
├── vercel.json           /api/(.*) -> /api rewrite
└── package.json
```

## Screens (from the doc's use cases)

| # | Screen | Doc use cases | Backed by |
|---|---|---|---|
| 1 | Cars | 5 (view available cars), mark available (rule 5) | `GET /api/cars`, `PATCH .../available` |
| 2 | Purchase | 1 (record purchase) + add seller, buy-back (rule 12) | `sp_record_purchase`, `sp_record_buyback` |
| 3 | Expenses | 2 (repair / paint / parts expenses) | `sp_record_maintenance` |
| 4 | Customers | 3 (register customer) | `INSERT customer` (CNIC trigger) |
| 5 | Sales | 4 (sale), token/refund (rule 7), transfer (rule 9), overdue (5) | `sp_reserve_car`, `sp_complete_sale`, `sp_cancel_reservation`, `sp_extend_payment_deadline`, `sp_record_ownership_transfer` |


## Setup (from scratch)

```bash
npm install
cp .env.example .env          # then paste the Neon connection strings

# database (only when the SQL changes)
psql "$DIRECT_URL" -v ON_ERROR_STOP=1 -f sql/01_schema.sql      # WARNING: drops all data
psql "$DIRECT_URL" -v ON_ERROR_STOP=1 -f sql/02_triggers.sql
psql "$DIRECT_URL" -v ON_ERROR_STOP=1 -f sql/03_procedures.sql
psql "$DIRECT_URL" -v ON_ERROR_STOP=1 -f sql/03b_backend_completion.sql   # must run after 03
psql "$DIRECT_URL" -v ON_ERROR_STOP=1 -f sql/04_seed.sql                  # empty database only
psql "$DIRECT_URL" -v ON_ERROR_STOP=1 -f sql/04b_more_seed.sql            # after 04, once
psql "$DIRECT_URL" -v ON_ERROR_STOP=1 -f sql/05_views.sql                 # safe to re-run

# run locally - two terminals
npm run dev                   # API  -> http://localhost:3000
npm run web                   # app  -> http://localhost:5173
```

## Deploy (free: Vercel Hobby + Neon free tier)

One-time setup:

1. Push this repo to GitHub.
2. vercel.com -> sign up with GitHub (Hobby plan) -> **Add New -> Project** -> import the repo.
3. Framework preset: **Vite** (build `vite build`, output `dist` - also set in `vercel.json`).
4. **Environment Variables**: `DATABASE_URL` = the Neon **pooled** string (host contains `-pooler`).
5. **Deploy**. Then open `https://<your-project>.vercel.app/api/ping` - it should return `{"ok":true,...}`.

After that, every `git push` to `main` redeploys automatically; pushes to other
branches get their own preview URL.

The SQL files are **not** run by Vercel. Whenever they change, run them against
Neon yourself with `psql "$DIRECT_URL" ...` (see Setup).

## Environments

| | Frontend | API | Database | Env var |
|---|---|---|---|---|
| Local | Vite :5173 | Express :3000 | Neon | `$DATABASE_URL` (or `$DIRECT_URL` for DDL) |
| Production | Vercel | Vercel function | Neon `main` | `DATABASE_URL` (pooled) |

## Conventions

- Values in SQL always via `$1, $2` — never template interpolation.
- Handlers wrapped in `ah(...)` so rejected promises reach the error middleware.
- Postgres error codes map to HTTP: `23505`→409, `23503`→400, `23514`→400, `P0001`→400 (trigger `RAISE`).
- Business rules live in the database (constraints + triggers), not in JS.
- Never run DDL from the app. `sql/*.sql` is the only schema source.
