// Use case 1 (rule 1): record a car purchase - seller, car, price, payment.
// Calls sp_record_purchase. Sellers can be added, edited and deleted
// on the same screen (delete only works for a seller with no purchases).
import { useState } from 'react';
import { api, day } from '../lib/api.js';
import { useForm, useList } from '../lib/hooks.js';
import { ErrorLine, Field, Msg, PaymentFields } from '../components/ui.jsx';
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
      setListMsg({ ok: true, text: `Seller ${x.name} deleted` });
      reloadSellers();
    } catch (e) {
      setListMsg({ ok: false, text: e.message });
    }
  };

  return (
    <>
    <section className="two-col">
      <form onSubmit={f.submit((v) => api.post('/api/purchases', v), 'Purchase recorded - car is now in preparation')}>
        <h2>Record a purchase</h2>
        <Field label="Seller">
          <select value={f.values.seller_id} onChange={f.set('seller_id')} required>
            <option value="">Choose seller...</option>
            {sellers.map((x) => <option key={x.seller_id} value={x.seller_id}>{x.name} ({x.seller_type})</option>)}
          </select>
        </Field>
        <div className="grid">
          <Field label="Model"><input value={f.values.model} onChange={f.set('model')} required /></Field>
          <Field label="Colour"><input value={f.values.colour} onChange={f.set('colour')} required /></Field>
          <Field label="Registration"><input value={f.values.registration} onChange={f.set('registration')} required /></Field>
          <Field label="Chassis no."><input value={f.values.chassis_no} onChange={f.set('chassis_no')} required /></Field>
          <Field label="Engine no."><input value={f.values.engine_no} onChange={f.set('engine_no')} required /></Field>
          <Field label="Buying price (Rs)"><input type="number" min="1" value={f.values.buying_price} onChange={f.set('buying_price')} required /></Field>
          <Field label="Purchase date"><input type="date" value={f.values.purchase_date} onChange={f.set('purchase_date')} /></Field>
          <PaymentFields values={f.values} set={f.set} />
        </div>
        <button type="submit">Record purchase</button>
        <Msg msg={f.msg} />
      </form>

      <form className="side" onSubmit={s.submit(saveSeller, editId ? 'Seller updated' : 'Seller added')}>
        <h3>{editId ? `Edit seller #${editId}` : 'New seller'}</h3>
        <Field label="Name"><input value={s.values.name} onChange={s.set('name')} required /></Field>
        <Field label="Type">
          <select value={s.values.seller_type} onChange={s.set('seller_type')}>
            <option value="customer">Customer</option>
            <option value="dealer">Dealer</option>
            <option value="mechanic">Mechanic</option>
          </select>
        </Field>
        <Field label="CNIC"><input value={s.values.cnic} onChange={s.set('cnic')} placeholder="42101-1234567-1" required /></Field>
        <Field label="CNIC expiry"><input type="date" value={s.values.cnic_expiry} onChange={s.set('cnic_expiry')} required /></Field>
        <Field label="Address"><input value={s.values.address} onChange={s.set('address')} required /></Field>
        <Field label="Business address"><input value={s.values.business_address} onChange={s.set('business_address')} /></Field>
        <button type="submit">{editId ? 'Save changes' : 'Add seller'}</button>
        {editId && <button type="button" className="ghost" onClick={cancelEdit}>Cancel</button>}
        <Msg msg={s.msg} />
      </form>
    </section>
    <section className="spaced">
      <h3>Sellers</h3>
      <Msg msg={listMsg} />
      <ErrorLine error={sellersError} />
      <table>
        <thead><tr><th>#</th><th>Name</th><th>Type</th><th>CNIC</th><th>CNIC expiry</th><th>Address</th><th></th></tr></thead>
        <tbody>
          {sellers.map((x) => (
            <tr key={x.seller_id}>
              <td>{x.seller_id}</td><td>{x.name}</td><td>{x.seller_type}</td><td>{x.cnic}</td>
              <td>{day(x.cnic_expiry)}</td><td>{x.address}</td>
              <td className="actions">
                <button className="small" onClick={() => startEdit(x)}>Edit</button>
                <button className="small danger" onClick={() => removeSeller(x)}>Delete</button>
              </td>
            </tr>
          ))}
          {sellers.length === 0 && !sellersError && <tr><td colSpan="7" className="empty">No sellers yet</td></tr>}
        </tbody>
      </table>
    </section>
    <section className="spaced">
      <Buyback onDone={reloadSellers} />
    </section>
    </>
  );
}
