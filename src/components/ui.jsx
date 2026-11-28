// Small shared pieces so every screen looks the same.
export function Field({ label, children }) {
  return (
    <label className="field">
      <span>{label}</span>
      {children}
    </label>
  );
}

export function Msg({ msg }) {
  if (!msg) return null;
  return <p className={msg.ok ? 'msg ok' : 'msg err'}>{msg.text}</p>;
}

export function ErrorLine({ error }) {
  return error ? <p className="msg err">Could not load: {error}</p> : null;
}

export function PaymentFields({ values, set }) {
  return (
    <>
      <Field label="Payment mode">
        <select value={values.payment_mode} onChange={set('payment_mode')} required>
          <option value="cash">Cash</option>
          <option value="cheque">Cheque</option>
          <option value="pay_order">Pay order</option>
        </select>
      </Field>
      <Field label={values.payment_mode === 'cash' ? 'Bank slip no. (optional)' : 'Reference no.'}>
        <input value={values.reference_no} onChange={set('reference_no')}
               required={values.payment_mode !== 'cash'} />
      </Field>
    </>
  );
}

export function Status({ value }) {
  return <span className={'badge ' + value.replace(/\s/g, '-')}>{value}</span>;
}
