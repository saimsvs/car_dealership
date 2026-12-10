import { useState } from 'react';
import Cars from './pages/Cars.jsx';
import Purchase from './pages/Purchase.jsx';
import Expenses from './pages/Expenses.jsx';
import Customers from './pages/Customers.jsx';
import Sales from './pages/Sales.jsx';
import { Icons, PageHeader } from './components/ui.jsx';

// The 5 screens from the Milestone 1 use cases. One user type
// (showroom staff), so there is no login - just tabs.
const TABS = [
  {
    id: 'cars',
    label: 'Cars',
    icon: Icons.cars,
    title: 'Inventory',
    description: 'Track every vehicle in the showroom and move prepared cars into the available list.',
    Page: Cars,
  },
  {
    id: 'purchase',
    label: 'Purchase',
    icon: Icons.purchase,
    title: 'Record a purchase',
    description: 'Log a new vehicle purchase from a seller and keep the seller directory up to date.',
    Page: Purchase,
  },
  {
    id: 'expenses',
    label: 'Expenses',
    icon: Icons.expenses,
    title: 'Maintenance expenses',
    description: 'Record repair, painting, parts, and cleaning costs against a vehicle.',
    Page: Expenses,
  },
  {
    id: 'customers',
    label: 'Customers',
    icon: Icons.customers,
    title: 'Customers',
    description: 'Register buyers and keep their identity and contact details on file.',
    Page: Customers,
  },
  {
    id: 'sales',
    label: 'Sales',
    icon: Icons.sales,
    title: 'Sales & reservations',
    description: 'Reserve cars, complete sales, handle cancellations, and track transfer status.',
    Page: Sales,
  },
];

export default function App() {
  const [tab, setTab] = useState('cars');
  const active = TABS.find((t) => t.id === tab) || TABS[0];
  const { Page } = active;

  return (
    <div className="app">
      <aside className="sidebar">
        <div className="brand">
          <div className="brand-mark" aria-hidden="true">
            <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.8">
              <path d="M5 14l1.2-4.2A2 2 0 018.1 8h7.8a2 2 0 011.9 1.4L19 14" strokeLinecap="round" strokeLinejoin="round" />
              <path d="M4 14h16v3.5a1 1 0 01-1 1h-1.5a1 1 0 01-1-1V17h-9v.5a1 1 0 01-1 1H5a1 1 0 01-1-1V14z" strokeLinejoin="round" />
              <circle cx="8.2" cy="15.7" r="1" fill="currentColor" stroke="none" />
              <circle cx="15.8" cy="15.7" r="1" fill="currentColor" stroke="none" />
            </svg>
          </div>
          <div>
            <div className="brand-name">Showroom Manager</div>
            <div className="brand-sub">Dealership operations</div>
          </div>
        </div>

        <nav className="nav" aria-label="Primary">
          <span className="nav-label">Workspace</span>
          {TABS.map((t) => (
            <button
              key={t.id}
              type="button"
              className={t.id === tab ? 'active' : ''}
              onClick={() => setTab(t.id)}
              aria-current={t.id === tab ? 'page' : undefined}
            >
              <span className="nav-icon">{t.icon}</span>
              <span className="nav-text">{t.label}</span>
            </button>
          ))}
        </nav>

        <div className="sidebar-foot">
          <strong>Showroom staff</strong>
          <span>Single-user workspace for day-to-day dealership operations.</span>
        </div>
      </aside>

      <main className="main">
        <div className="page">
          <PageHeader title={active.title} description={active.description} />
          <Page />
        </div>
      </main>
    </div>
  );
}
