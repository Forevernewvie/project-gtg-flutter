import cors from 'cors';
import crypto from 'crypto';
import express, {
  type NextFunction,
  type Request,
  type Response,
} from 'express';
import fs from 'fs';
import path from 'path';

import {
  parseUpdateQuery,
  validateVersionsPayload,
  type VersionsMap,
} from './validation.js';

export interface AppOptions {
  dataFile: string;
  adminSecret?: string | undefined;
  corsAllowedOrigins?: string[] | undefined;
}

function timingSafeEquals(provided: string, expected: string): boolean {
  const providedDigest = crypto.createHash('sha256').update(provided).digest();
  const expectedDigest = crypto.createHash('sha256').update(expected).digest();
  return crypto.timingSafeEqual(providedDigest, expectedDigest);
}

function writeJsonAtomic(filePath: string, data: unknown): void {
  const dir = path.dirname(filePath);
  if (!fs.existsSync(dir)) {
    fs.mkdirSync(dir, { recursive: true });
  }

  const tmpPath = `${filePath}.${process.pid}.${crypto.randomUUID()}.tmp`;
  const payload = `${JSON.stringify(data, null, 2)}\n`;
  let fd: number | undefined;
  try {
    fd = fs.openSync(tmpPath, 'w', 0o600);
    fs.writeFileSync(fd, payload, 'utf-8');
    fs.fsyncSync(fd);
    fs.closeSync(fd);
    fd = undefined;
    fs.renameSync(tmpPath, filePath);
  } catch (error) {
    if (fd !== undefined) {
      try {
        fs.closeSync(fd);
      } catch {
        // Ignore close failure while propagating original error.
      }
    }
    try {
      if (fs.existsSync(tmpPath)) {
        fs.unlinkSync(tmpPath);
      }
    } catch {
      // Ignore cleanup failure while propagating original error.
    }
    throw error;
  }
}

function createRateLimiter(options: { windowMs: number; maxRequests: number }) {
  const hits = new Map<string, { count: number; resetAt: number }>();

  return (req: Request, res: Response, next: NextFunction): void => {
    const now = Date.now();
    const key = req.ip || req.socket.remoteAddress || 'unknown';
    const existing = hits.get(key);

    if (!existing || existing.resetAt <= now) {
      if (hits.size > 5000) {
        for (const [k, entry] of hits) {
          if (entry.resetAt <= now) hits.delete(k);
        }
      }
      hits.set(key, { count: 1, resetAt: now + options.windowMs });
      next();
      return;
    }

    existing.count += 1;
    if (existing.count > options.maxRequests) {
      const retryAfterSec = Math.max(1, Math.ceil((existing.resetAt - now) / 1000));
      res.setHeader('Retry-After', String(retryAfterSec));
      res.status(429).json({ error: 'Too many requests' });
      return;
    }

    next();
  };
}

function readVersionsFromDisk(dataFile: string): VersionsMap | null {
  if (!fs.existsSync(dataFile)) return null;
  const raw = fs.readFileSync(dataFile, 'utf-8');
  const parsed: unknown = JSON.parse(raw);
  const validated = validateVersionsPayload(parsed);
  if (!validated.ok) {
    throw new Error(`Invalid versions data file: ${validated.error}`);
  }
  return validated.value;
}

export function createApp(options: AppOptions) {
  const app = express();
  app.disable('x-powered-by');

  const allowedOrigins = new Set(
    (options.corsAllowedOrigins ?? []).map((o) => o.trim()).filter(Boolean),
  );
  const adminSecret = options.adminSecret?.trim() || '';

  let cachedVersions: VersionsMap | null = null;

  app.use((_req, res, next) => {
    res.setHeader('X-Content-Type-Options', 'nosniff');
    res.setHeader('X-Frame-Options', 'DENY');
    res.setHeader('Referrer-Policy', 'no-referrer');
    next();
  });

  app.use(
    cors({
      origin(origin, callback) {
        // Native mobile apps omit Origin; allow only explicitly listed web origins.
        if (!origin || allowedOrigins.has(origin)) {
          callback(null, true);
          return;
        }
        callback(null, false);
      },
    }),
  );

  app.use(express.json({ limit: '16kb' }));

  const adminRateLimit = createRateLimiter({ windowMs: 60_000, maxRequests: 10 });

  app.get('/health', (_req: Request, res: Response) => {
    res.json({
      status: 'ok',
      adminConfigured: adminSecret.length >= 16,
    });
  });

  app.get('/api/v1/check-update', (req: Request, res: Response) => {
    try {
      const parsed = parseUpdateQuery(req.query as Record<string, unknown>);
      if (!parsed.ok) {
        res.status(400).json({ error: parsed.error });
        return;
      }

      if (!cachedVersions) {
        cachedVersions = readVersionsFromDisk(options.dataFile);
      }
      if (!cachedVersions) {
        res.status(500).json({ error: 'Server data not found' });
        return;
      }

      const platformData = cachedVersions[parsed.platform];
      if (platformData.maintenance.isActive) {
        res.json({
          updateRequired: false,
          updateType: 'NONE',
          maintenance: platformData.maintenance,
        });
        return;
      }

      const updateRequired = parsed.versionCode < platformData.versionCode;
      const updateType = updateRequired ? platformData.updateType : 'NONE';

      res.json({
        updateRequired,
        updateType,
        latestVersion: {
          code: platformData.versionCode,
          name: platformData.versionName,
        },
        title: platformData.title,
        message: platformData.message,
        storeUrl: platformData.storeUrl,
        maintenance: { isActive: false },
      });
    } catch (error) {
      console.error('Error handling check-update:', error);
      res.status(500).json({ error: 'Internal server error' });
    }
  });

  app.post('/api/v1/admin/version', adminRateLimit, (req: Request, res: Response) => {
    try {
      if (adminSecret.length < 16) {
        res.status(503).json({ error: 'Admin endpoint is disabled' });
        return;
      }

      const providedSecret = req.header('X-Admin-Secret') ?? '';
      if (!providedSecret || !timingSafeEquals(providedSecret, adminSecret)) {
        res.status(401).json({ error: 'Unauthorized' });
        return;
      }

      const validated = validateVersionsPayload(req.body);
      if (!validated.ok) {
        res.status(400).json({ error: validated.error });
        return;
      }

      writeJsonAtomic(options.dataFile, validated.value);
      cachedVersions = validated.value;
      res.json({ success: true, message: 'Version info updated successfully' });
    } catch (error) {
      console.error('Error handling admin update:', error);
      res.status(500).json({ error: 'Internal server error' });
    }
  });

  app.use((err: unknown, _req: Request, res: Response, _next: NextFunction) => {
    if (
      err instanceof SyntaxError &&
      'status' in err &&
      (err as { status?: number }).status === 400
    ) {
      res.status(400).json({ error: 'Invalid JSON body' });
      return;
    }
    console.error('Unhandled server error:', err);
    res.status(500).json({ error: 'Internal server error' });
  });

  return app;
}
