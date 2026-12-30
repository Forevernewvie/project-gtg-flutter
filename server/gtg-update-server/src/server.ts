import 'dotenv/config';
import path from 'path';

import { createApp } from './app.js';

const PORT = Number.parseInt(process.env.PORT ?? '3000', 10);
const DATA_FILE =
  process.env.DATA_FILE?.trim() || path.resolve(process.cwd(), 'data/versions.json');
const ADMIN_SECRET = process.env.ADMIN_SECRET?.trim() || '';
const CORS_ALLOWED_ORIGINS = (process.env.CORS_ALLOWED_ORIGINS ?? '')
  .split(',')
  .map((item) => item.trim())
  .filter(Boolean);

if (ADMIN_SECRET.length > 0 && ADMIN_SECRET.length < 16) {
  console.error('ADMIN_SECRET must be at least 16 characters when configured.');
  process.exit(1);
}

const app = createApp({
  dataFile: DATA_FILE,
  adminSecret: ADMIN_SECRET,
  corsAllowedOrigins: CORS_ALLOWED_ORIGINS,
});

const server = app.listen(Number.isFinite(PORT) ? PORT : 3000, () => {
  const addr = server.address();
  const port = typeof addr === 'object' && addr ? addr.port : PORT;
  console.log(`GTG update server listening on http://localhost:${port}`);
  if (ADMIN_SECRET.length < 16) {
    console.warn('ADMIN_SECRET not set: /api/v1/admin/version is disabled.');
  }
});

function shutdown(signal: string): void {
  console.log(`Received ${signal}, shutting down gracefully...`);
  server.close(() => process.exit(0));
  setTimeout(() => process.exit(1), 5000).unref();
}

process.on('SIGTERM', () => shutdown('SIGTERM'));
process.on('SIGINT', () => shutdown('SIGINT'));
