import { defineConfig } from 'vite';
import react from '@vitejs/plugin-react';

// In dev, Vite serves the React app on :5173 and forwards /api
// to the Express server on :3000, so the frontend can always
// call relative URLs like fetch('/api/cars') - same as on Vercel.
export default defineConfig({
  plugins: [react()],
  server: {
    port: 5173,
    proxy: { '/api': 'http://localhost:3000' },
  },
});
