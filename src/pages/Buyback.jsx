// Rule 12 / implied use case "record a buy-back".
// The showroom buys back a car it sold, from the same customer,
// within 2 months, if staff confirm it is not accident-damaged.
//
// sp_record_buyback needs a seller row with the customer's CNIC
// (Customer and Seller are separate tables - doc section 4.3), so
// if none exists yet this form creates it from the customer record.
import { api, day, money } from '../lib/api.js';
import { useForm, useList } from '../lib/hooks.js';
import { Field, Msg, PaymentFields } from '../components/ui.jsx';

const EMPTY = { sale_id: '', buying_price: '', condition_acceptable: false, payment_mode: 'cash', reference_no: '' };

const twoMonthsAfter = (d) => {
  const x = new Date(String(d).slice(0, 10));
  x.setMonth(x.getMonth() + 2);
  return x;
};

export default function Buyback({ onDone }) {
  const [sales, , reloadSales] = useList('/api/sales');
  const [customers] = useList('/api/customers');
  const [sellers, , reloadSellers] = useList('/api/sellers');
  const f = useForm(EMPTY);

  // Latest completed sale of each car that is still sold, inside the 2-month window.
  const eligible = sales.filter(
    (s) => s.sale_status === 'completed' && s.car_status === 'sold' && new Date() <= twoMonthsAfter(s.sale_date)
  );
  const chosen = eligible.find((s) => String(s.sale_id) === String(f.values.sale_id));

  const submit = async (v) => {
    const sale = eligible.find((s) => String(s.sale_id) === String(v.sale_id));
    const customer = customers.find((c) => c.customer_id === sale.cust_id);
    if (!customer) throw new Error('customer record not found');

    let seller = sellers.find((s) => s.cnic === customer.cnic);
    if (!seller) {
      await api.post('/api/sellers', {
        name: customer.name, cnic: customer.cnic, cnic_expiry: day(customer.cnic_expiry),
        address: customer.address, business_address: customer.business_address, seller_type: 'customer',
      });
      const fresh = await api.get('/api/sellers');
      seller = fresh.find((s) => s.cnic === customer.cnic);
    }

    await api.post('/api/purchases/buyback', {
      car_id: sale.car_id,
      customer_id: sale.cust_id,
      seller_id: seller.seller_id,
      buying_price: v.buying_price,
      condition_acceptable: v.condition_acceptable,
      payment_mode: v.payment_mode,
      reference_no: v.reference_no,
    });
    reloadSales();
    reloadSellers();
    onDone?.();
  };

  return (
    <form onSubmit={f.submit(submit, 'Buy-back recorded - car is back in preparation')}>
      <h2>Record a buy-back</h2>
      <p className="hint">Only cars sold in the last 2 months, bought back from the same customer (rule 12).</p>
      <div className="grid">
        <Field label="Car sold earlier">
          <select value={f.values.sale_id} onChange={f.set('sale_id')} required>
            <option value="">{eligible.length ? 'Choose sold car...' : 'No car eligible for buy-back'}</option>
            {eligible.map((s) => (
              <option key={s.sale_id} value={s.sale_id}>
                {s.registration} - {s.model} (sold to {s.customer} on {day(s.sale_date)})
              </option>
            ))}
          </select>
        </Field>
        <Field label="Buy-back price (Rs)">
          <input type="number" min="1" value={f.values.buying_price} onChange={f.set('buying_price')} required />
        </Field>
        <PaymentFields values={f.values} set={f.set} />
      </div>
      {chosen && <p className="hint">Sold for {money(chosen.selling_price)} to {chosen.customer}.</p>}
      <label className="check">
        <input
          type="checkbox"
          checked={f.values.condition_acceptable}
          onChange={(e) => f.set('condition_acceptable')({ target: { value: e.target.checked } })}
          required
        />
        Car has not been in an accident or badly damaged
      </label>
      <button type="submit">Record buy-back</button>
      <Msg msg={f.msg} />
    </form>
  );
}
