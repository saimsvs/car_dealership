// Use case 4 + rules 7, 8, 9 + use case 5's overdue lists.
//   Reserve (token)  -> sp_reserve_car
//   Complete         -> sp_complete_sale
//   Cancel (refund)  -> sp_cancel_reservation
//   Extend deadline  -> sp_extend_payment_deadline (rule 8, repeat customers)
//   Transfer done    -> sp_record_ownership_transfer
import { useEffect, useRef, useState } from 'react';
import { api, day, money } from '../lib/api.js';
import { useForm, useList } from '../lib/hooks.js';
import { AlertIcon, EmptyRow, ErrorLine, Field, Msg, PaymentFields, Status } from '../components/ui.jsx';

const EMPTY = { car_id: '', cust_id: '', emp_id: '', selling_price: '', token_amount: '', payment_mode: 'cash', reference_no: '' };

export default function Sales() {
  const [cars, , reloadCars] = useList('/api/cars?status=available');
  const [customers] = useList('/api/customers');
  const [employees] = useList('/api/employees');
  const [sales, error, reloadSales, loading] = useList('/api/sales');
  const [msg, setMsg] = useState(null);
  const [paying, setPaying] = useState(null);     // sale being completed
  const [extending, setExtending] = useState(null); // sale getting more time
  const panelRef = useRef(null);  // Complete / Extend panel (opens below the table)
  const listRef = useRef(null);   // sales table, where the result message shows

  // The panel opens under a long table, so bring it into view.
  useEffect(() => {
    if (paying || extending) panelRef.current?.scrollIntoView({ behavior: 'smooth', block: 'center' });
  }, [paying, extending]);

  // After a panel action succeeds the panel closes, so show the result above the table.
  const done = (text) => {
    setMsg({ ok: true, text });
    listRef.current?.scrollIntoView({ behavior: 'smooth', block: 'start' });
  };
  const f = useForm(EMPTY);
  const pay = useForm({ payment_mode: 'cash', reference_no: '' });
  const ext = useForm({ new_due_date: '', additional_token: '', payment_mode: 'cash', reference_no: '' });

  const refresh = () => { reloadSales(); reloadCars(); };
  const act = async (fn, text) => {
    try { await fn(); setMsg({ ok: true, text }); refresh(); }
    catch (e) { setMsg({ ok: false, text: e.message }); }
  };

  const overdue = sales.filter((s) => s.payment_overdue || s.transfer_overdue);

  return (
    <div className="stack">
      <form className="form-card" onSubmit={f.submit(async (v) => { await api.post('/api/sales', v); refresh(); }, 'Car reserved successfully.')}>
        <div className="section-head">
          <div>
            <h3>Reserve a car</h3>
            <p>Record a token payment to reserve an available car for a customer.</p>
          </div>
        </div>

        <div className="grid">
          <Field label="Car">
            <select value={f.values.car_id} onChange={f.set('car_id')} required>
              <option value="">Select an available car...</option>
              {cars.map((c) => <option key={c.car_id} value={c.car_id}>{c.registration} — {c.model}</option>)}
            </select>
          </Field>
          <Field label="Customer">
            <select value={f.values.cust_id} onChange={f.set('cust_id')} required>
              <option value="">Select a customer...</option>
              {customers.map((c) => <option key={c.customer_id} value={c.customer_id}>{c.name}</option>)}
            </select>
          </Field>
          <Field label="Salesperson">
            <select value={f.values.emp_id} onChange={f.set('emp_id')} required>
              <option value="">Select an employee...</option>
              {employees.map((e) => <option key={e.emp_id} value={e.emp_id}>{e.name}</option>)}
            </select>
          </Field>
          <Field label="Agreed price (Rs)">
            <input type="number" min="1" value={f.values.selling_price} onChange={f.set('selling_price')} placeholder="0" required />
          </Field>
          <Field label="Token amount (Rs)">
            <input type="number" min="1" value={f.values.token_amount} onChange={f.set('token_amount')} placeholder="0" required />
          </Field>
          <PaymentFields values={f.values} set={f.set} />
        </div>

        <div className="btn-row">
          <button type="submit" className="btn">Reserve car</button>
        </div>
        <Msg msg={f.msg} />
      </form>

      {overdue.length > 0 && (
        <div className="alert" role="status">
          <AlertIcon />
          <div className="alert-body">
            <div className="alert-title">Attention needed</div>
            <div>
              {overdue.length} {overdue.length === 1 ? 'sale needs' : 'sales need'} follow-up:{' '}
              {overdue.map((s) => `#${s.sale_id} ${s.registration} (${s.payment_overdue ? 'payment overdue' : 'transfer overdue'})`).join(', ')}.
            </div>
          </div>
        </div>
      )}

      <section className="card" ref={listRef}>
        <div className="card-body">
          <div className="section-head">
            <div>
              <h3>Sales records</h3>
              <p>Manage reservations, complete payments, and confirm ownership transfers.</p>
            </div>
            <span className="count-pill">{loading ? 'Loading…' : `${sales.length} ${sales.length === 1 ? 'record' : 'records'}`}</span>
          </div>

          <Msg msg={msg} />
          <ErrorLine error={error} />

          <div className="table-wrap">
            <table>
              <thead>
                <tr>
                  <th>ID</th>
                  <th>Car</th>
                  <th>Customer</th>
                  <th>Price</th>
                  <th>Paid</th>
                  <th>Status</th>
                  <th>Pay by</th>
                  <th>Transfer</th>
                  <th style={{ textAlign: 'right' }}>Actions</th>
                </tr>
              </thead>
              <tbody>
                {sales.map((s) => (
                  <tr key={s.sale_id} className={s.payment_overdue || s.transfer_overdue ? 'overdue' : ''}>
                    <td className="row-muted mono">#{s.sale_id}</td>
                    <td>
                      <strong>{s.registration}</strong>
                      <div className="row-muted" style={{ fontSize: 12, marginTop: 2 }}>{s.model}</div>
                    </td>
                    <td>{s.customer}</td>
                    <td className="mono">{money(s.selling_price)}</td>
                    <td className="mono">{money(s.paid)}</td>
                    <td><Status value={s.sale_status} /></td>
                    <td className="mono">{s.sale_status === 'reserved' ? day(s.payment_due_date) : <span className="row-muted">—</span>}</td>
                    <td>
                      {s.sale_status === 'completed' ? (
                        <div>
                          <Status value={s.transfer_status || 'pending'} />
                          <div className="row-muted" style={{ fontSize: 12, marginTop: 6 }}>Due {day(s.transfer_due_date)}</div>
                        </div>
                      ) : (
                        <span className="row-muted">—</span>
                      )}
                    </td>
                    <td className="actions">
                      <div className="actions-inner">
                        {s.sale_status === 'reserved' && (
                          <>
                            <button className="btn btn-secondary btn-sm" type="button" onClick={() => { setExtending(null); setPaying(s); pay.setMsg(null); }}>
                              Complete
                            </button>
                            <button className="btn btn-ghost btn-sm" type="button" onClick={() => { setPaying(null); setExtending(s); ext.setMsg(null); }}>
                              Extend
                            </button>
                            <button
                              className="btn btn-ghost btn-sm"
                              type="button"
                              onClick={() => act(
                                () => api.post(`/api/sales/${s.sale_id}/cancel`, { payment_mode: 'cash' }),
                                `Sale #${s.sale_id} cancelled and token refunded.`
                              )}
                            >
                              Cancel
                            </button>
                          </>
                        )}
                        {s.sale_status === 'completed' && s.transfer_status !== 'completed' && (
                          <button
                            className="btn btn-secondary btn-sm"
                            type="button"
                            onClick={() => act(
                              () => api.patch(`/api/sales/${s.sale_id}/transfer`),
                              `Sale #${s.sale_id} marked as transferred.`
                            )}
                          >
                            Mark transferred
                          </button>
                        )}
                        {!(s.sale_status === 'reserved' || (s.sale_status === 'completed' && s.transfer_status !== 'completed')) && (
                          <span className="row-muted">—</span>
                        )}
                      </div>
                    </td>
                  </tr>
                ))}
                {loading && sales.length === 0 && !error && (
                  <tr><td colSpan={9} className="empty">Loading sales...</td></tr>
                )}
                {!loading && sales.length === 0 && !error && (
                  <EmptyRow colSpan={9} title="No sales yet" text="Reserve an available car to create the first sales record." />
                )}
              </tbody>
            </table>
          </div>
        </div>
      </section>

      {extending && (
        <form className="panel" ref={panelRef} onSubmit={ext.submit(async (v) => {
          await api.post(`/api/sales/${extending.sale_id}/extend`, v);
          setExtending(null);
          refresh();
          done(`Sale #${extending.sale_id}: deadline extended to ${v.new_due_date}.`);
        }, 'Deadline extended successfully.')}>
          <div className="panel-head">
            <div>
              <h3>Extend payment deadline — sale #{extending.sale_id}</h3>
              <p className="panel-meta">
                {extending.registration} — {extending.model} &middot; Current deadline <strong>{day(extending.payment_due_date)}</strong> &middot; Paid so far <strong>{money(extending.paid)}</strong>
              </p>
            </div>
            <button type="button" className="btn btn-ghost btn-sm" onClick={() => setExtending(null)}>Close</button>
          </div>
          <p className="hint">Rule 8: repeat customers can get more time against a bigger token.</p>
          <div className="grid">
            <Field label="New deadline">
              <input type="date" value={ext.values.new_due_date} onChange={ext.set('new_due_date')} required />
            </Field>
            <Field label="Extra token (Rs)">
              <input type="number" min="1" value={ext.values.additional_token} onChange={ext.set('additional_token')} placeholder="0" required />
            </Field>
            <PaymentFields values={ext.values} set={ext.set} />
          </div>
          <div className="btn-row">
            <button type="submit" className="btn">Extend deadline</button>
            <button type="button" className="btn btn-secondary" onClick={() => setExtending(null)}>Cancel</button>
          </div>
          <Msg msg={ext.msg} />
        </form>
      )}

      {paying && (
        <form
          className="panel"
          ref={panelRef}
          onSubmit={pay.submit(async (v) => {
            await api.post(`/api/sales/${paying.sale_id}/complete`, { ...v, amount: paying.selling_price - paying.paid });
            setPaying(null);
            refresh();
            done(`Sale #${paying.sale_id} completed - car sold, ownership transfer due in 7 days.`);
          }, 'Sale completed successfully.')}
        >
          <div className="panel-head">
            <div>
              <h3>Complete sale #{paying.sale_id}</h3>
              <p className="panel-meta">
                {paying.registration} — {paying.model} &middot; Remaining balance <strong>{money(paying.selling_price - paying.paid)}</strong>
              </p>
            </div>
            <button type="button" className="btn btn-ghost btn-sm" onClick={() => setPaying(null)}>Close</button>
          </div>

          <div className="grid">
            <PaymentFields values={pay.values} set={pay.set} />
          </div>

          <div className="btn-row">
            <button type="submit" className="btn">Record final payment</button>
            <button type="button" className="btn btn-secondary" onClick={() => setPaying(null)}>Cancel</button>
          </div>
          <Msg msg={pay.msg} />
        </form>
      )}
    </div>
  );
}
