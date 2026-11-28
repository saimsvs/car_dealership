import { useState } from 'react';
import Cars from './pages/Cars.jsx';
import Purchase from './pages/Purchase.jsx';
import Expenses from './pages/Expenses.jsx';
import Customers from './pages/Customers.jsx';
import Sales from './pages/Sales.jsx';

// The 5 screens from the Milestone 1 use cases. One user type
// (showroom staff), so there is no login - just tabs.
const TABS = [
  { id: 'cars', label: 'Cars', Page: Cars },
  { id: 'purchase', label: 'Purchase', Page: Purchase },
  { id: 'expenses', label: 'Expenses', Page: Expenses },
  { id: 'customers', label: 'Customers', Page: Customers },
  { id: 'sales', label: 'Sales', Page: Sales },
];

export default function App() {
  const [tab, setTab] = useState('cars');
  const { Page } = TABS.find((t) => t.id === tab);
  return (
    <div className="app">
      <header>
        <h1>Showroom Manager</h1>
        <nav>
          {TABS.map((t) => (
            <button key={t.id} className={t.id === tab ? 'active' : ''} onClick={() => setTab(t.id)}>
              {t.label}
            </button>
          ))}
        </nav>
      </header>
      <main>
        <Page />
      </main>
    </div>
  );
}
