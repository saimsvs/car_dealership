// Shared UI pieces used across screens.

export function Field({ label, children, hint }) {
  return (
    <label className="field">
      <span className="field-label">{label}</span>
      {children}
      {hint ? <span className="inline-note">{hint}</span> : null}
    </label>
  );
}

export function Msg({ msg }) {
  if (!msg) return null;
  return <p className={`msg ${msg.ok ? 'ok' : 'err'}`} role="status">{msg.text}</p>;
}

export function ErrorLine({ error }) {
  if (!error) return null;
  return <p className="msg err">Could not load data: {error}</p>;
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
        <input
          value={values.reference_no}
          onChange={set('reference_no')}
          required={values.payment_mode !== 'cash'}
          placeholder={values.payment_mode === 'cash' ? 'Optional' : 'Enter reference number'}
        />
      </Field>
    </>
  );
}

export function Status({ value }) {
  const label = value || 'unknown';
  const cls = String(label).toLowerCase().replace(/\s+/g, '-');
  return <span className={`badge ${cls}`}>{label}</span>;
}

export function PageHeader({ title, description, meta }) {
  return (
    <div className="page-header">
      <div>
        <h2>{title}</h2>
        {description ? <p className="page-lead">{description}</p> : null}
      </div>
      {meta ? <div className="page-meta">{meta}</div> : null}
    </div>
  );
}

export function EmptyRow({ colSpan, title, text }) {
  return (
    <tr>
      <td colSpan={colSpan} className="empty">
        <div className="empty-state">
          <div className="empty-icon" aria-hidden="true">
            <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.6">
              <path d="M7 7h10M7 12h10M7 17h6" strokeLinecap="round" />
              <rect x="3" y="4" width="18" height="16" rx="3" />
            </svg>
          </div>
          <div className="empty-title">{title}</div>
          {text ? <div className="empty-text">{text}</div> : null}
        </div>
      </td>
    </tr>
  );
}

export function AlertIcon() {
  return (
    <svg className="alert-icon" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.8" aria-hidden="true">
      <path d="M12 8v5" strokeLinecap="round" />
      <circle cx="12" cy="16" r="0.8" fill="currentColor" stroke="none" />
      <path d="M10.3 4.5l-7 12.1A2 2 0 005 19.5h14a2 2 0 001.7-2.9l-7-12.1a2 2 0 00-3.4 0z" />
    </svg>
  );
}

// Simple inline icons for navigation.
export const Icons = {
  cars: (
    <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.8" aria-hidden="true">
      <path d="M5 14l1.2-4.2A2 2 0 018.1 8h7.8a2 2 0 011.9 1.4L19 14" strokeLinecap="round" strokeLinejoin="round" />
      <path d="M4 14h16v3.5a1 1 0 01-1 1h-1.5a1 1 0 01-1-1V17h-9v.5a1 1 0 01-1 1H5a1 1 0 01-1-1V14z" strokeLinejoin="round" />
      <circle cx="8.2" cy="15.7" r="1" fill="currentColor" stroke="none" />
      <circle cx="15.8" cy="15.7" r="1" fill="currentColor" stroke="none" />
    </svg>
  ),
  purchase: (
    <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.8" aria-hidden="true">
      <path d="M7 7V6a3 3 0 016 0v1" strokeLinecap="round" />
      <path d="M5 7h14l-1 13H6L5 7z" strokeLinejoin="round" />
      <path d="M9 11h6" strokeLinecap="round" />
    </svg>
  ),
  expenses: (
    <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.8" aria-hidden="true">
      <path d="M14.5 4.5l5 5-9 9H5.5v-5l9-9z" strokeLinejoin="round" />
      <path d="M12.5 6.5l5 5" strokeLinecap="round" />
    </svg>
  ),
  customers: (
    <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.8" aria-hidden="true">
      <path d="M16 11a3 3 0 10-2.2-5" strokeLinecap="round" />
      <path d="M17.5 18.5c0-2.2-1.8-3.5-4-3.5" strokeLinecap="round" />
      <circle cx="9.5" cy="8.5" r="3" />
      <path d="M4 19c0-2.8 2.4-4.5 5.5-4.5S15 16.2 15 19" strokeLinecap="round" />
    </svg>
  ),
  sales: (
    <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.8" aria-hidden="true">
      <path d="M4 19h16" strokeLinecap="round" />
      <path d="M7 16V9" strokeLinecap="round" />
      <path d="M12 16V5" strokeLinecap="round" />
      <path d="M17 16v-7" strokeLinecap="round" />
    </svg>
  ),
};
