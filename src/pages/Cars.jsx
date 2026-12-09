// Use case 5 (view available cars) + mark a prepared car available (rule 5).
// Reads the v_car_inventory view, which adds buying price, expenses and
// total cost (rule 3) to each car.
import { useState } from 'react';
import { api, money } from '../lib/api.js';
import { useList } from '../lib/hooks.js';
import { ErrorLine, Msg, Status } from '../components/ui.jsx';

const FILTERS = ['', 'in preparation', 'available', 'reserved', 'sold'];

export default function Cars() {
  const [status, setStatus] = useState('available');
  const [cars, error, reload] = useList('/api/cars' + (status ? '?status=' + encodeURIComponent(status) : ''));
  const [msg, setMsg] = useState(null);

  const markAvailable = async (id) => {
    try {
      await api.patch(`/api/cars/${id}/available`);
      setMsg({ ok: true, text: `Car ${id} is now available` });
      reload();
    } catch (e) {
      setMsg({ ok: false, text: e.message });
    }
  };

  return (
    <section>
      <h2>Cars</h2>
      <div className="toolbar">
        {FILTERS.map((f) => (
          <button key={f || 'all'} className={f === status ? 'chip active' : 'chip'} onClick={() => setStatus(f)}>
            {f || 'all'}
          </button>
        ))}
      </div>
      <Msg msg={msg} />
      <ErrorLine error={error} />
      <table>
        <thead>
          <tr><th>#</th><th>Model</th><th>Registration</th><th>Colour</th><th>Chassis</th><th>Bought for</th><th>Expenses</th><th>Total cost</th><th>Status</th><th></th></tr>
        </thead>
        <tbody>
          {cars.map((c) => (
            <tr key={c.car_id}>
              <td>{c.car_id}</td><td>{c.model}</td><td>{c.registration}</td><td>{c.colour}</td>
              <td>{c.chassis_no}</td><td>{money(c.buying_price)}</td><td>{money(c.expenses)}</td><td>{money(c.total_cost)}</td><td><Status value={c.status} /></td>
              <td>{c.status === 'in preparation' && (
                <button className="small" onClick={() => markAvailable(c.car_id)}>Mark available</button>
              )}</td>
            </tr>
          ))}
          {cars.length === 0 && !error && <tr><td colSpan="10" className="empty">No cars</td></tr>}
        </tbody>
      </table>
    </section>
  );
}
