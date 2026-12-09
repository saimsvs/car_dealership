// Use case 3: register a customer, plus edit and delete (full CRUD).
// An expired CNIC is refused by the trg_cnic_customer trigger (on
// insert and update), and its message is shown here. A customer with
// sales can't be deleted: the sale foreign key refuses it.
import { useState } from 'react';
import { api, day } from '../lib/api.js';
import { useForm, useList } from '../lib/hooks.js';
import { ErrorLine, Field, Msg } from '../components/ui.jsx';

const EMPTY = { name: '', cnic: '', cnic_expiry: '', address: '', business_address: '' };

export default function Customers() {
  const [rows, error, reload] = useList('/api/customers');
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
      setMsg({ ok: true, text: `Customer ${c.name} deleted` });
      reload();
    } catch (e) {
      setMsg({ ok: false, text: e.message });
    }
  };

  return (
    <section>
      <form onSubmit={f.submit(save, editId ? 'Customer updated' : 'Customer registered')}>
        <h2>{editId ? `Edit customer #${editId}` : 'Register a customer'}</h2>
        <div className="grid">
          <Field label="Name"><input value={f.values.name} onChange={f.set('name')} required /></Field>
          <Field label="CNIC"><input value={f.values.cnic} onChange={f.set('cnic')} placeholder="42101-1234567-1" required /></Field>
          <Field label="CNIC expiry"><input type="date" value={f.values.cnic_expiry} onChange={f.set('cnic_expiry')} required /></Field>
          <Field label="Address"><input value={f.values.address} onChange={f.set('address')} required /></Field>
          <Field label="Business address"><input value={f.values.business_address} onChange={f.set('business_address')} /></Field>
        </div>
        <button type="submit">{editId ? 'Save changes' : 'Register'}</button>
        {editId && <button type="button" className="ghost" onClick={cancelEdit}>Cancel</button>}
        <Msg msg={f.msg} />
      </form>

      <h3>Customers</h3>
      <Msg msg={msg} />
      <ErrorLine error={error} />
      <table>
        <thead><tr><th>#</th><th>Name</th><th>CNIC</th><th>CNIC expiry</th><th>Address</th><th></th></tr></thead>
        <tbody>
          {rows.map((c) => (
            <tr key={c.customer_id}>
              <td>{c.customer_id}</td><td>{c.name}</td><td>{c.cnic}</td><td>{day(c.cnic_expiry)}</td><td>{c.address}</td>
              <td className="actions">
                <button className="small" onClick={() => startEdit(c)}>Edit</button>
                <button className="small danger" onClick={() => remove(c)}>Delete</button>
              </td>
            </tr>
          ))}
          {rows.length === 0 && !error && <tr><td colSpan="6" className="empty">No customers yet</td></tr>}
        </tbody>
      </table>
    </section>
  );
}
