// Use case 4 + rules 7, 8, 9 + use case 5's overdue lists.
//   Reserve (token)  -> sp_reserve_car
//   Complete         -> sp_complete_sale
//   Cancel (refund)  -> sp_cancel_reservation
//   Extend deadline  -> sp_extend_payment_deadline (rule 8, repeat customers)
//   Transfer done    -> sp_record_ownership_transfer
import { useState } from 'react';
import { api, day, money } from '../lib/api.js';
import { useForm, useList } from '../lib/hooks.js';
import { ErrorLine, Field, Msg, PaymentFields, Status } from '../components/ui.jsx';

const EMPTY = { car_id: '', cust_id: '', emp_id: '', selling_price: '', token_amount: '', payment_mode: 'cash', reference_no: '' };

export default function Sales() {
  const [cars, , reloadCars] = useList('/api/cars?status=available');
  const [customers] = useList('/api/customers');
  const [employees] = useList('/api/employees');
  const [sales, error, reloadSales] = useList('/api/sales');
  const [msg, setMsg] = useState(null);
  const [paying, setPaying] = useState(null);     // sale being completed
  const [extending, setExtending] = useState(null); // sale getting more time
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
    <section>
      <form onSubmit={f.submit(async (v) => { await api.post('/api/sales', v); refresh(); }, 'Car reserved')}>
        <h2>Reserve a car (token)</h2>
        <div className="grid">
          <Field label="Car">
            <select value={f.values.car_id} onChange={f.set('car_id')} required>
              <option value="">Choose available car...</option>
              {cars.map((c) => <option key={c.car_id} value={c.car_id}>{c.registration} - {c.model}</option>)}
            </select>
          </Field>
          <Field label="Customer">
            <select value={f.values.cust_id} onChange={f.set('cust_id')} required>
              <option value="">Choose customer...</option>
              {customers.map((c) => <option key={c.customer_id} value={c.customer_id}>{c.name}</option>)}
            </select>
          </Field>
          <Field label="Salesperson">
            <select value={f.values.emp_id} onChange={f.set('emp_id')} required>
              <option value="">Choose employee...</option>
              {employees.map((e) => <option key={e.emp_id} value={e.emp_id}>{e.name}</option>)}
            </select>
          </Field>
          <Field label="Agreed price (Rs)"><input type="number" min="1" value={f.values.selling_price} onChange={f.set('selling_price')} required /></Field>
          <Field label="Token (Rs)"><input type="number" min="1" value={f.values.token_amount} onChange={f.set('token_amount')} required /></Field>
          <PaymentFields values={f.values} set={f.set} />
        </div>
        <button type="submit">Reserve</button>
        <Msg msg={f.msg} />
      </form>

      {overdue.length > 0 && (
        <div className="alert">
          <strong>Overdue:</strong>{' '}
          {overdue.map((s) => `#${s.sale_id} ${s.registration} (${s.payment_overdue ? 'payment' : 'transfer'})`).join(', ')}
        </div>
      )}

      <h3>Sales</h3>
      <Msg msg={msg} />
      <ErrorLine error={error} />
      <table>
        <thead>
          <tr><th>#</th><th>Car</th><th>Customer</th><th>Price</th><th>Paid</th><th>Status</th><th>Pay by</th><th>Transfer</th><th></th></tr>
        </thead>
        <tbody>
          {sales.map((s) => (
            <tr key={s.sale_id} className={s.payment_overdue || s.transfer_overdue ? 'overdue' : ''}>
              <td>{s.sale_id}</td>
              <td>{s.registration} - {s.model}</td>
              <td>{s.customer}</td>
              <td>{money(s.selling_price)}</td>
              <td>{money(s.paid)}</td>
              <td><Status value={s.sale_status} /></td>
              <td>{s.sale_status === 'reserved' ? day(s.payment_due_date) : ''}</td>
              <td>{s.sale_status === 'completed' ? `${s.transfer_status} (due ${day(s.transfer_due_date)})` : ''}</td>
              <td className="actions">
                {s.sale_status === 'reserved' && (
                  <>
                    <button className="small" onClick={() => { setExtending(null); setPaying(s); pay.setMsg(null); }}>Complete</button>
                    <button className="small ghost" onClick={() => { setPaying(null); setExtending(s); ext.setMsg(null); }}>Extend</button>
                    <button className="small ghost" onClick={() => act(
                      () => api.post(`/api/sales/${s.sale_id}/cancel`, { payment_mode: 'cash' }),
                      `Sale ${s.sale_id} cancelled, token refunded`)}>Cancel</button>
                  </>
                )}
                {s.sale_status === 'completed' && s.transfer_status !== 'completed' && (
                  <button className="small" onClick={() => act(
                    () => api.patch(`/api/sales/${s.sale_id}/transfer`),
                    `Sale ${s.sale_id} transferred`)}>Transfer done</button>
                )}
              </td>
            </tr>
          ))}
          {sales.length === 0 && !error && <tr><td colSpan="9" className="empty">No sales yet</td></tr>}
        </tbody>
      </table>

      {extending && (
        <form className="panel" onSubmit={ext.submit(async (v) => {
          await api.post(`/api/sales/${extending.sale_id}/extend`, v);
          setExtending(null); refresh();
        }, 'Deadline extended')}>
          <h3>Extend payment deadline - sale #{extending.sale_id}: {extending.registration}</h3>
          <p className="hint">
            Rule 8: repeat customers can get more time against a bigger token.
            Current deadline {day(extending.payment_due_date)}, paid so far {money(extending.paid)}.
          </p>
          <div className="grid">
            <Field label="New deadline"><input type="date" value={ext.values.new_due_date} onChange={ext.set('new_due_date')} required /></Field>
            <Field label="Extra token (Rs)"><input type="number" min="1" value={ext.values.additional_token} onChange={ext.set('additional_token')} required /></Field>
            <PaymentFields values={ext.values} set={ext.set} />
          </div>
          <button type="submit">Extend deadline</button>
          <button type="button" className="ghost" onClick={() => setExtending(null)}>Close</button>
          <Msg msg={ext.msg} />
        </form>
      )}

      {paying && (
        <form className="panel" onSubmit={pay.submit(async (v) => {
          await api.post(`/api/sales/${paying.sale_id}/complete`, { ...v, amount: paying.selling_price - paying.paid });
          setPaying(null); refresh();
        }, 'Sale completed')}>
          <h3>Complete sale #{paying.sale_id}: {paying.registration}</h3>
          <p>Remaining to pay: <strong>{money(paying.selling_price - paying.paid)}</strong></p>
          <div className="grid"><PaymentFields values={pay.values} set={pay.set} /></div>
          <button type="submit">Record final payment</button>
          <button type="button" className="ghost" onClick={() => setPaying(null)}>Close</button>
          <Msg msg={pay.msg} />
        </form>
      )}
    </section>
  );
}
