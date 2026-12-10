import { useState } from 'react';
import { api, day } from '../lib/api.js';
import { useForm, useList } from '../lib/hooks.js';
import { EmptyRow, ErrorLine, Field, Msg, PaymentFields } from '../components/ui.jsx';
import Buyback from './Buyback.jsx';

const EMPTY = {
  seller_id: '', model: '', registration: '', chassis_no: '', engine_no: '', colour: '',
  buying_price: '', purchase_date: '', payment_mode: 'cash', reference_no: '',
};
const EMPTY_SELLER = { name: '', cnic: '', cnic_expiry: '', address: '', business_address: '', seller_type: 'customer' };

export default function Purchase() {
  const [sellers, sellersError, reloadSellers] = useList('/api/sellers');
  const f = useForm(EMPTY);
  const s = useForm(EMPTY_SELLER);
  const [editId, setEditId] = useState(null);
  const [listMsg, setListMsg] = useState(null);

  const saveSeller = async (v) => {
    if (editId) await api.put(`/api/sellers/${editId}`, v);
    else await api.post('/api/sellers', v);
    setEditId(null);
    reloadSellers();
  };

  const startEdit = (x) => {
    setEditId(x.seller_id);
    s.setMsg(null);
    s.setValues({
      name: x.name, cnic: x.cnic, cnic_expiry: day(x.cnic_expiry), address: x.address,
      business_address: x.business_address || '', seller_type: x.seller_type,
    });
  };

  const cancelEdit = () => { setEditId(null); s.setValues(EMPTY_SELLER); s.setMsg(null); };

  const removeSeller = async (x) => {
    if (!window.confirm(`Delete seller ${x.name}?`)) return;
    try {
      await api.del(`/api/sellers/${x.seller_id}`);
      if (editId === x.seller_id) cancelEdit();
      setListMsg({ ok: true, text: `Seller ${x.name} deleted.` });
      reloadSellers();
    } catch (e) {
      setListMsg({ ok: false, text: e.message });
    }
  };

  return (
    <div className="stack">
      <div className="two-col">
        <form className="form-card" onSubmit={f.submit((v) => api.post('/api/purchases', v), 'Purchase recorded — car is now in preparation.')}>
          <div className="section-head">
            <div>
              <h3>Purchase details</h3>
              <p>Enter the seller, vehicle, and payment information for the new purchase.</p>
            </div>
          </div>

          <Field label="Seller">
            <select value={f.values.seller_id} onChange={f.set('seller_id')} required>
              <option value="">Select a seller...</option>
              {sellers.map((x) => <option key={x.seller_id} value={x.seller_id}>{x.name} ({x.seller_type})</option>)}
            </select>
          </Field>

          <div className="divider" />

          <div className="grid">
            <Field label="Model">
              <input value={f.values.model} onChange={f.set('model')} placeholder="e.g. Toyota Corolla GLi" required />
            </Field>
            <Field label="Colour">
              <input value={f.values.colour} onChange={f.set('colour')} placeholder="e.g. White" required />
            </Field>
            <Field label="Registration">
              <input value={f.values.registration} onChange={f.set('registration')} placeholder="e.g. LEA-21-1234" required />
            </Field>
            <Field label="Chassis no.">
              <input value={f.values.chassis_no} onChange={f.set('chassis_no')} required />
            </Field>
            <Field label="Engine no.">
              <input value={f.values.engine_no} onChange={f.set('engine_no')} required />
            </Field>
            <Field label="Buying price (Rs)">
              <input type="number" min="1" value={f.values.buying_price} onChange={f.set('buying_price')} placeholder="0" required />
            </Field>
            <Field label="Purchase date">
              <input type="date" value={f.values.purchase_date} onChange={f.set('purchase_date')} />
            </Field>
            <PaymentFields values={f.values} set={f.set} />
          </div>

          <div className="btn-row">
            <button type="submit" className="btn">Record purchase</button>
            <span className="inline-note">The car will be added with status “in preparation”.</span>
          </div>
          <Msg msg={f.msg} />
        </form>

        <form className="form-card" onSubmit={s.submit(saveSeller, editId ? 'Seller updated successfully.' : 'Seller added successfully.')}>
          <div className="section-head">
            <div>
              <h3>{editId ? `Edit seller #${editId}` : 'Add a seller'}</h3>
              <p>{editId ? 'Update the seller details, then save your changes.' : 'Create a seller record you can use for purchases.'}</p>
            </div>
          </div>

          <div className="stack">
            <Field label="Name">
              <input value={s.values.name} onChange={s.set('name')} placeholder="Full name" required />
            </Field>
            <Field label="Type">
              <select value={s.values.seller_type} onChange={s.set('seller_type')}>
                <option value="customer">Customer</option>
                <option value="dealer">Dealer</option>
                <option value="mechanic">Mechanic</option>
              </select>
            </Field>
            <Field label="CNIC">
              <input value={s.values.cnic} onChange={s.set('cnic')} placeholder="42101-1234567-1" required />
            </Field>
            <Field label="CNIC expiry">
              <input type="date" value={s.values.cnic_expiry} onChange={s.set('cnic_expiry')} required />
            </Field>
            <Field label="Address">
              <input value={s.values.address} onChange={s.set('address')} placeholder="Street, city" required />
            </Field>
            <Field label="Business address (optional)">
              <input value={s.values.business_address} onChange={s.set('business_address')} placeholder="Optional" />
            </Field>
          </div>

          <div className="btn-row" style={{ marginTop: 20 }}>
            <button type="submit" className="btn btn-secondary">{editId ? 'Save changes' : 'Add seller'}</button>
            {editId && <button type="button" className="btn btn-ghost" onClick={cancelEdit}>Cancel</button>}
          </div>
          <Msg msg={s.msg} />
        </form>
      </div>

      <section className="card">
        <div className="card-body">
          <div className="section-head">
            <div>
              <h3>Sellers</h3>
              <p>People and dealers you buy vehicles from.</p>
            </div>
            <span className="count-pill">{sellers.length} {sellers.length === 1 ? 'seller' : 'sellers'}</span>
          </div>
          <Msg msg={listMsg} />
          <ErrorLine error={sellersError} />
          <div className="table-wrap">
            <table>
              <thead>
                <tr>
                  <th>ID</th>
                  <th>Name</th>
                  <th>Type</th>
                  <th>CNIC</th>
                  <th>CNIC expiry</th>
                  <th>Address</th>
                  <th style={{ textAlign: 'right' }}>Actions</th>
                </tr>
              </thead>
              <tbody>
                {sellers.map((x) => (
                  <tr key={x.seller_id}>
                    <td className="row-muted mono">#{x.seller_id}</td>
                    <td><strong>{x.name}</strong></td>
                    <td style={{ textTransform: 'capitalize' }}>{x.seller_type}</td>
                    <td className="mono">{x.cnic}</td>
                    <td className="mono">{day(x.cnic_expiry)}</td>
                    <td>{x.address}</td>
                    <td className="actions">
                      <div className="actions-inner">
                        <button className="btn btn-secondary btn-sm" type="button" onClick={() => startEdit(x)}>Edit</button>
                        <button className="btn btn-danger btn-sm" type="button" onClick={() => removeSeller(x)}>Delete</button>
                      </div>
                    </td>
                  </tr>
                ))}
                {sellers.length === 0 && !sellersError && (
                  <EmptyRow colSpan={7} title="No sellers yet" text="Add a seller to record your first purchase." />
                )}
              </tbody>
            </table>
          </div>
        </div>
      </section>

      <section className="card">
        <div className="card-body">
          <Buyback onDone={reloadSellers} />
        </div>
      </section>
    </div>
  );
}
