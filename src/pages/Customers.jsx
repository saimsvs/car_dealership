// Use case 3: register a customer. An expired CNIC is refused by
// the trg_cnic_customer trigger, and its message is shown here.
import { api, day } from '../lib/api.js';
import { useForm, useList } from '../lib/hooks.js';
import { ErrorLine, Field, Msg } from '../components/ui.jsx';

const EMPTY = { name: '', cnic: '', cnic_expiry: '', address: '', business_address: '' };

export default function Customers() {
  const [rows, error, reload] = useList('/api/customers');
  const f = useForm(EMPTY);

  return (
    <section>
      <form onSubmit={f.submit(async (v) => { await api.post('/api/customers', v); reload(); }, 'Customer registered')}>
        <h2>Register a customer</h2>
        <div className="grid">
          <Field label="Name"><input value={f.values.name} onChange={f.set('name')} required /></Field>
          <Field label="CNIC"><input value={f.values.cnic} onChange={f.set('cnic')} placeholder="42101-1234567-1" required /></Field>
          <Field label="CNIC expiry"><input type="date" value={f.values.cnic_expiry} onChange={f.set('cnic_expiry')} required /></Field>
          <Field label="Address"><input value={f.values.address} onChange={f.set('address')} required /></Field>
          <Field label="Business address"><input value={f.values.business_address} onChange={f.set('business_address')} /></Field>
        </div>
        <button type="submit">Register</button>
        <Msg msg={f.msg} />
      </form>

      <h3>Customers</h3>
      <ErrorLine error={error} />
      <table>
        <thead><tr><th>#</th><th>Name</th><th>CNIC</th><th>CNIC expiry</th><th>Address</th></tr></thead>
        <tbody>
          {rows.map((c) => (
            <tr key={c.customer_id}>
              <td>{c.customer_id}</td><td>{c.name}</td><td>{c.cnic}</td><td>{day(c.cnic_expiry)}</td><td>{c.address}</td>
            </tr>
          ))}
          {rows.length === 0 && !error && <tr><td colSpan="5" className="empty">No customers yet</td></tr>}
        </tbody>
      </table>
    </section>
  );
}
