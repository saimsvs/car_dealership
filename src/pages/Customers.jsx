import { useState } from 'react';
import { api, day } from '../lib/api.js';
import { useForm, useList } from '../lib/hooks.js';
import { EmptyRow, ErrorLine, Field, Msg } from '../components/ui.jsx';

const EMPTY = { name: '', cnic: '', cnic_expiry: '', address: '', business_address: '' };

export default function Customers() {
  const [rows, error, reload, loading] = useList('/api/customers');
  const f = useForm(EMPTY);
  const [editId, setEditId] = useState(null);
  const [msg, setMsg] = useState(null);

  const save = async (v) => {
    if (editId) await api.put(`/api/customers/${editId}`, v);
    else await api.post('/api/customers', v);
    setEditId(null);
    reload();
  };

  const startEdit = (c) => {
    setEditId(c.customer_id);
    f.setMsg(null);
    f.setValues({
      name: c.name, cnic: c.cnic, cnic_expiry: day(c.cnic_expiry),
      address: c.address, business_address: c.business_address || '',
    });
  };

  const cancelEdit = () => { setEditId(null); f.setValues(EMPTY); f.setMsg(null); };

  const remove = async (c) => {
    if (!window.confirm(`Delete customer ${c.name}?`)) return;
    try {
      await api.del(`/api/customers/${c.customer_id}`);
      if (editId === c.customer_id) cancelEdit();
      setMsg({ ok: true, text: `Customer ${c.name} deleted.` });
      reload();
    } catch (e) {
      setMsg({ ok: false, text: e.message });
    }
  };

  return (
    <div className="stack">
      <form className="form-card" onSubmit={f.submit(save, editId ? 'Customer updated successfully.' : 'Customer registered successfully.')}>
        <div className="section-head">
          <div>
            <h3>{editId ? `Edit customer #${editId}` : 'Register a customer'}</h3>
            <p>{editId ? 'Update the customer details, then save your changes.' : 'Add a customer record before reserving or completing a sale. CNIC expiry is validated automatically.'}</p>
          </div>
        </div>

        <div className="grid">
          <Field label="Name">
            <input value={f.values.name} onChange={f.set('name')} placeholder="Full name" required />
          </Field>
          <Field label="CNIC">
            <input value={f.values.cnic} onChange={f.set('cnic')} placeholder="42101-1234567-1" required />
          </Field>
          <Field label="CNIC expiry">
            <input type="date" value={f.values.cnic_expiry} onChange={f.set('cnic_expiry')} required />
          </Field>
          <Field label="Address">
            <input value={f.values.address} onChange={f.set('address')} placeholder="Street, city" required />
          </Field>
          <Field label="Business address (optional)">
            <input value={f.values.business_address} onChange={f.set('business_address')} placeholder="Optional" />
          </Field>
        </div>

        <div className="btn-row">
          <button type="submit" className="btn">{editId ? 'Save changes' : 'Register customer'}</button>
          {editId && <button type="button" className="btn btn-ghost" onClick={cancelEdit}>Cancel</button>}
        </div>
        <Msg msg={f.msg} />
      </form>

      <section className="card">
        <div className="card-body">
          <div className="section-head">
            <div>
              <h3>Customer directory</h3>
              <p>Registered customers available for sales and reservations.</p>
            </div>
            <span className="count-pill">{loading ? 'Loading…' : `${rows.length} ${rows.length === 1 ? 'customer' : 'customers'}`}</span>
          </div>

          <Msg msg={msg} />
          <ErrorLine error={error} />
          <div className="table-wrap">
            <table>
              <thead>
                <tr>
                  <th>ID</th>
                  <th>Name</th>
                  <th>CNIC</th>
                  <th>CNIC expiry</th>
                  <th>Address</th>
                  <th style={{ textAlign: 'right' }}>Actions</th>
                </tr>
              </thead>
              <tbody>
                {rows.map((c) => (
                  <tr key={c.customer_id}>
                    <td className="row-muted mono">#{c.customer_id}</td>
                    <td><strong>{c.name}</strong></td>
                    <td className="mono">{c.cnic}</td>
                    <td className="mono">{day(c.cnic_expiry)}</td>
                    <td>{c.address}</td>
                    <td className="actions">
                      <div className="actions-inner">
                        <button className="btn btn-secondary btn-sm" type="button" onClick={() => startEdit(c)}>Edit</button>
                        <button className="btn btn-danger btn-sm" type="button" onClick={() => remove(c)}>Delete</button>
                      </div>
                    </td>
                  </tr>
                ))}
                {loading && rows.length === 0 && !error && (
                  <tr><td colSpan={6} className="empty">Loading customers...</td></tr>
                )}
                {!loading && rows.length === 0 && !error && (
                  <EmptyRow colSpan={6} title="No customers yet" text="Register a customer to get started." />
                )}
              </tbody>
            </table>
          </div>
        </div>
      </section>
    </div>
  );
}
