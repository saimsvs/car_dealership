// Use case 2 (rule 3): record repair, painting, parts or cleaning
// expenses against a car, with the person paid.
import { api, money } from '../lib/api.js';
import { useForm, useList } from '../lib/hooks.js';
import { ErrorLine, Field, Msg } from '../components/ui.jsx';

const EMPTY = { car_id: '', car_part: '', cost: '', owed_to: '' };

export default function Expenses() {
  const [cars] = useList('/api/cars');
  const [rows, error, reload] = useList('/api/maintenance');
  const f = useForm(EMPTY);
  // sp_record_maintenance only accepts cars still being prepared
  const openCars = cars.filter((c) => c.status === 'in preparation');

  return (
    <section>
      <form onSubmit={f.submit(async (v) => { await api.post('/api/maintenance', v); reload(); }, 'Expense recorded')}>
        <h2>Record an expense</h2>
        <div className="grid">
          <Field label="Car">
            <select value={f.values.car_id} onChange={f.set('car_id')} required>
              <option value="">Choose car in preparation...</option>
              {openCars.map((c) => <option key={c.car_id} value={c.car_id}>{c.registration} - {c.model}</option>)}
            </select>
          </Field>
          <Field label="Work / part"><input value={f.values.car_part} onChange={f.set('car_part')} placeholder="e.g. paint, brake pads" required /></Field>
          <Field label="Cost (Rs)"><input type="number" min="1" value={f.values.cost} onChange={f.set('cost')} required /></Field>
          <Field label="Paid to / owed to"><input value={f.values.owed_to} onChange={f.set('owed_to')} placeholder="mechanic, painter..." required /></Field>
        </div>
        <button type="submit">Add expense</button>
        <Msg msg={f.msg} />
      </form>

      <h3>All expenses</h3>
      <ErrorLine error={error} />
      <table>
        <thead><tr><th>#</th><th>Car</th><th>Work / part</th><th>Cost</th><th>Owed to</th></tr></thead>
        <tbody>
          {rows.map((r) => (
            <tr key={r.repair_id}>
              <td>{r.repair_id}</td><td>{r.registration} - {r.model}</td><td>{r.car_part}</td>
              <td>{money(r.cost)}</td><td>{r.owed_to}</td>
            </tr>
          ))}
          {rows.length === 0 && !error && <tr><td colSpan="5" className="empty">No expenses yet</td></tr>}
        </tbody>
      </table>
    </section>
  );
}
