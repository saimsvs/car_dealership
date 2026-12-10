// Use case 5 (view available cars) + mark a prepared car available (rule 5).
// Total cost = buying price + expenses (rule 3), from fn_total_car_cost.
import { useState } from 'react';
import { api, money } from '../lib/api.js';
import { useList } from '../lib/hooks.js';
import { EmptyRow, ErrorLine, Msg, Status } from '../components/ui.jsx';

const FILTERS = [
  { value: 'available', label: 'Available' },
  { value: 'in preparation', label: 'In preparation' },
  { value: 'reserved', label: 'Reserved' },
  { value: 'sold', label: 'Sold' },
  { value: '', label: 'All cars' },
];

export default function Cars() {
  const [status, setStatus] = useState('available');
  const [cars, error, reload, loading] = useList('/api/cars' + (status ? '?status=' + encodeURIComponent(status) : ''));
  const [msg, setMsg] = useState(null);

  const markAvailable = async (id) => {
    try {
      await api.patch(`/api/cars/${id}/available`);
      setMsg({ ok: true, text: `Car #${id} is now available for sale.` });
      reload();
    } catch (e) {
      setMsg({ ok: false, text: e.message });
    }
  };

  const activeFilter = FILTERS.find((f) => f.value === status);

  return (
    <section className="card">
      <div className="card-body">
        <div className="section-head">
          <div>
            <h3>Vehicle inventory</h3>
            <p>
              {activeFilter?.value
                ? `Showing ${activeFilter.label.toLowerCase()} vehicles.`
                : 'Showing all vehicles across every status.'}
            </p>
          </div>
          <div className="toolbar">
            {FILTERS.map((f) => (
              <button
                key={f.value || 'all'}
                type="button"
                className={f.value === status ? 'chip active' : 'chip'}
                onClick={() => setStatus(f.value)}
              >
                {f.label}
              </button>
            ))}
          </div>
        </div>

        <Msg msg={msg} />
        <ErrorLine error={error} />

        <div className="table-wrap">
          <table>
            <thead>
              <tr>
                <th>ID</th>
                <th>Model</th>
                <th>Registration</th>
                <th>Colour</th>
                <th>Chassis no.</th>
                <th>Total cost</th>
                <th>Status</th>
                <th style={{ textAlign: 'right' }}>Action</th>
              </tr>
            </thead>
            <tbody>
              {cars.map((c) => (
                <tr key={c.car_id}>
                  <td className="row-muted mono">#{c.car_id}</td>
                  <td><strong>{c.model}</strong></td>
                  <td className="mono">{c.registration}</td>
                  <td>{c.colour}</td>
                  <td className="mono row-muted">{c.chassis_no}</td>
                  <td className="mono">{money(c.total_cost)}</td>
                  <td><Status value={c.status} /></td>
                  <td className="actions">
                    {c.status === 'in preparation' ? (
                      <button className="btn btn-secondary btn-sm" type="button" onClick={() => markAvailable(c.car_id)}>
                        Mark available
                      </button>
                    ) : (
                      <span className="row-muted">—</span>
                    )}
                  </td>
                </tr>
              ))}
              {loading && cars.length === 0 && !error && (
                <tr>
                  <td colSpan={8} className="empty">Loading vehicles...</td>
                </tr>
              )}
              {!loading && cars.length === 0 && !error && (
                <EmptyRow
                  colSpan={8}
                  title="No cars found"
                  text={status ? 'There are no vehicles matching this filter right now.' : 'Add a purchase to get started.'}
                />
              )}
            </tbody>
          </table>
        </div>
        <div style={{ marginTop: 14, display: 'flex', justifyContent: 'space-between', gap: 12, flexWrap: 'wrap' }}>
          <span className="count-pill">{loading ? 'Loading…' : `${cars.length} ${cars.length === 1 ? 'vehicle' : 'vehicles'}`}</span>
          <span className="inline-note">Tip: mark prepared cars as available when they are ready for sale.</span>
        </div>
      </div>
    </section>
  );
}
