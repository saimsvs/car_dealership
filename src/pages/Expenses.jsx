// Use case 2 (rule 3): record repair, painting, parts or cleaning
// expenses against a car, with the person paid.
import { api, money } from '../lib/api.js';
import { useForm, useList } from '../lib/hooks.js';
import { EmptyRow, ErrorLine, Field, Msg } from '../components/ui.jsx';

const EMPTY = { car_id: '', car_part: '', cost: '', owed_to: '' };

export default function Expenses() {
  const [cars] = useList('/api/cars');
  const [rows, error, reload, loading] = useList('/api/maintenance');
  const f = useForm(EMPTY);
  // sp_record_maintenance only accepts cars still being prepared
  const openCars = cars.filter((c) => c.status === 'in preparation');

  return (
    <div className="stack">
      <form className="form-card" onSubmit={f.submit(async (v) => { await api.post('/api/maintenance', v); reload(); }, 'Expense recorded successfully.')}>
        <div className="section-head">
          <div>
            <h3>Add an expense</h3>
            <p>Log maintenance work or parts for a car that is still in the showroom pipeline.</p>
          </div>
        </div>

        <div className="grid">
          <Field label="Car">
            <select value={f.values.car_id} onChange={f.set('car_id')} required>
              <option value="">Select a car in preparation...</option>
              {openCars.map((c) => <option key={c.car_id} value={c.car_id}>{c.registration} — {c.model}</option>)}
            </select>
          </Field>
          <Field label="Work / part">
            <input value={f.values.car_part} onChange={f.set('car_part')} placeholder="e.g. Paint, brake pads" required />
          </Field>
          <Field label="Cost (Rs)">
            <input type="number" min="1" value={f.values.cost} onChange={f.set('cost')} placeholder="0" required />
          </Field>
          <Field label="Paid to / owed to">
            <input value={f.values.owed_to} onChange={f.set('owed_to')} placeholder="Mechanic, painter..." required />
          </Field>
        </div>

        <div className="btn-row">
          <button type="submit" className="btn">Add expense</button>
        </div>
        <Msg msg={f.msg} />
      </form>

      <section className="card">
        <div className="card-body">
          <div className="section-head">
            <div>
              <h3>Expense history</h3>
              <p>All recorded maintenance and preparation costs.</p>
            </div>
            <span className="count-pill">{loading ? 'Loading…' : `${rows.length} ${rows.length === 1 ? 'entry' : 'entries'}`}</span>
          </div>

          <ErrorLine error={error} />
          <div className="table-wrap">
            <table>
              <thead>
                <tr>
                  <th>ID</th>
                  <th>Car</th>
                  <th>Work / part</th>
                  <th>Cost</th>
                  <th>Owed to</th>
                </tr>
              </thead>
              <tbody>
                {rows.map((r) => (
                  <tr key={r.repair_id}>
                    <td className="row-muted mono">#{r.repair_id}</td>
                    <td><strong>{r.registration}</strong> <span className="row-muted">— {r.model}</span></td>
                    <td>{r.car_part}</td>
                    <td className="mono">{money(r.cost)}</td>
                    <td>{r.owed_to}</td>
                  </tr>
                ))}
                {loading && rows.length === 0 && !error && (
                <tr><td colSpan={5} className="empty">Loading expenses...</td></tr>
              )}
              {!loading && rows.length === 0 && !error && (
                  <EmptyRow colSpan={5} title="No expenses recorded" text="Expenses you add will appear here." />
                )}
              </tbody>
            </table>
          </div>
        </div>
      </section>
    </div>
  );
}
