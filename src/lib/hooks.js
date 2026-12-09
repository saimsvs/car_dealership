import { useCallback, useEffect, useState } from 'react';
import { api } from './api.js';

// Load a list from the API; returns [rows, error, reload].
export function useList(url) {
  const [rows, setRows] = useState([]);
  const [error, setError] = useState('');
  const reload = useCallback(() => {
    api.get(url).then((r) => { setRows(r); setError(''); }).catch((e) => setError(e.message));
  }, [url]);
  useEffect(reload, [reload]);
  return [rows, error, reload];
}

// Form state + submit with a status message.
export function useForm(initial) {
  const [values, setValues] = useState(initial);
  const [msg, setMsg] = useState(null); // { ok, text }
  const set = (k) => (e) => setValues((v) => ({ ...v, [k]: e.target.value }));
  const submit = (fn, okText) => async (e) => {
    e.preventDefault();
    try {
      await fn(values);
      setMsg({ ok: true, text: okText });
      setValues(initial);
    } catch (err) {
      setMsg({ ok: false, text: err.message });
    }
  };
  return { values, set, submit, msg, setMsg, setValues };
}
