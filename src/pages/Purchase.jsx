// Use case 1 (rule 1): record a car purchase - seller, car, price, payment.
// Calls sp_record_purchase. Sellers can be added on the same screen.
import { api } from '../lib/api.js';
import { useForm, useList } from '../lib/hooks.js';
import { Field, Msg, PaymentFields } from '../components/ui.jsx';
import Buyback from './Buyback.jsx';

const EMPTY = {
  seller_id: '', model: '', registration: '', chassis_no: '', engine_no: '', colour: '',
  buying_price: '', purchase_date: '', payment_mode: 'cash', reference_no: '',
};
const EMPTY_SELLER = { name: '', cnic: '', cnic_expiry: '', address: '', business_address: '', seller_type: 'customer' };

export default function Purchase() {
  const [sellers, , reloadSellers] = useList('/api/sellers');
  const f = useForm(EMPTY);
  const s = useForm(EMPTY_SELLER);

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

      <form className="side" onSubmit={s.submit(async (v) => { await api.post('/api/sellers', v); reloadSellers(); }, 'Seller added')}>
        <h3>New seller</h3>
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
        <button type="submit">Add seller</button>
        <Msg msg={s.msg} />
      </form>
    </section>
    <section className="spaced">
      <Buyback onDone={reloadSellers} />
    </section>
    </>
  );
}
