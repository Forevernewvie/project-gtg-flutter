import assert from 'node:assert/strict';
import fs from 'node:fs';
import type { AddressInfo } from 'node:net';
import os from 'node:os';
import path from 'node:path';
import { afterEach, describe, it } from 'node:test';

import { createApp } from '../src/app.js';

const tempDirs: string[] = [];

function createTempVersionsFile(contents: unknown): string {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'gtg-server-test-'));
  tempDirs.push(dir);
  const filePath = path.join(dir, 'versions.json');
  fs.writeFileSync(filePath, JSON.stringify(contents, null, 2), 'utf-8');
  return filePath;
}

const VALID_VERSIONS = {
  android: {
    versionCode: 23,
    versionName: '1.2.3',
    updateType: 'OPTIONAL',
    title: 'PROJECT GTG 1.2.3',
    message: 'Update available',
    storeUrl:
      'https://play.google.com/store/apps/details?id=com.forevernewvie.projectgtg',
    maintenance: { isActive: false, message: '' },
  },
  ios: {
    versionCode: 23,
    versionName: '1.2.3',
    updateType: 'OPTIONAL',
    title: 'PROJECT GTG 1.2.3',
    message: 'Update available',
    storeUrl: 'https://apps.apple.com',
    maintenance: { isActive: false, message: '' },
  },
};

async function startTestServer(options: Parameters<typeof createApp>[0]) {
  const app = createApp(options);
  const server = app.listen(0);
  await new Promise<void>((resolve) => server.once('listening', resolve));
  const addr = server.address() as AddressInfo;
  const baseUrl = `http://127.0.0.1:${addr.port}`;
  return {
    baseUrl,
    close: () =>
      new Promise<void>((resolve, reject) =>
        server.close((err) => (err ? reject(err) : resolve())),
      ),
  };
}

afterEach(() => {
  while (tempDirs.length > 0) {
    const dir = tempDirs.pop();
    if (dir && fs.existsSync(dir)) {
      fs.rmSync(dir, { recursive: true, force: true });
    }
  }
});

describe('gtg-update-server', () => {
  it('validates /health, /check-update, prototype pollution, and NaN queries', async () => {
    const dataFile = createTempVersionsFile(VALID_VERSIONS);
    const srv = await startTestServer({ dataFile });
    try {
      const health = await fetch(`${srv.baseUrl}/health`);
      assert.equal(health.status, 200);
      assert.equal(health.headers.get('x-content-type-options'), 'nosniff');
      const healthJson = (await health.json()) as Record<string, unknown>;
      assert.equal(healthJson.status, 'ok');
      assert.equal(healthJson.adminConfigured, false);

      const ok = await fetch(
        `${srv.baseUrl}/api/v1/check-update?platform=android&versionCode=22`,
      );
      assert.equal(ok.status, 200);
      const okJson = (await ok.json()) as {
        updateRequired: boolean;
        updateType: string;
        latestVersion: { code: number; name: string };
      };
      assert.equal(okJson.updateRequired, true);
      assert.equal(okJson.updateType, 'OPTIONAL');
      assert.equal(okJson.latestVersion.code, 23);

      const upToDate = await fetch(
        `${srv.baseUrl}/api/v1/check-update?platform=android&versionCode=23`,
      );
      assert.equal(upToDate.status, 200);
      assert.equal(
        ((await upToDate.json()) as { updateRequired: boolean }).updateRequired,
        false,
      );

      for (const badQuery of [
        'platform=toString&versionCode=1',
        'platform=__proto__&versionCode=1',
        'platform=constructor&versionCode=1',
        'platform=android&versionCode=abc',
        'platform=android&versionCode=15xyz',
        'platform=android&versionCode=0',
      ]) {
        const res = await fetch(`${srv.baseUrl}/api/v1/check-update?${badQuery}`);
        assert.equal(res.status, 400, `Expected 400 for ${badQuery}`);
      }
    } finally {
      await srv.close();
    }
  });

  it('protects admin route (disabled without secret, timing-safe auth, validation, atomic write, malformed JSON)', async () => {
    const dataFile = createTempVersionsFile(VALID_VERSIONS);
    const disabledSrv = await startTestServer({ dataFile });
    try {
      const res = await fetch(`${disabledSrv.baseUrl}/api/v1/admin/version`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json', 'X-Admin-Secret': 'super-secret-key' },
        body: JSON.stringify(VALID_VERSIONS),
      });
      assert.equal(res.status, 503);
    } finally {
      await disabledSrv.close();
    }

    const secret = 'test-admin-secret-at-least-32-bytes-long!';
    const srv = await startTestServer({ dataFile, adminSecret: secret });
    try {
      const malformed = await fetch(`${srv.baseUrl}/api/v1/admin/version`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json', 'X-Admin-Secret': secret },
        body: '{invalid-json',
      });
      assert.equal(malformed.status, 400);

      const unauth = await fetch(`${srv.baseUrl}/api/v1/admin/version`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json', 'X-Admin-Secret': 'super-secret-key' },
        body: JSON.stringify(VALID_VERSIONS),
      });
      assert.equal(unauth.status, 401);

      const badBody = await fetch(`${srv.baseUrl}/api/v1/admin/version`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json', 'X-Admin-Secret': secret },
        body: JSON.stringify({
          ...VALID_VERSIONS,
          android: { ...VALID_VERSIONS.android, storeUrl: 'javascript:alert(1)' },
        }),
      });
      assert.equal(badBody.status, 400);

      const nextVersions = {
        ...VALID_VERSIONS,
        android: { ...VALID_VERSIONS.android, versionCode: 24, versionName: '1.2.4' },
      };
      const ok = await fetch(`${srv.baseUrl}/api/v1/admin/version`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json', 'X-Admin-Secret': secret },
        body: JSON.stringify(nextVersions),
      });
      assert.equal(ok.status, 200);

      const updatedCheck = await fetch(
        `${srv.baseUrl}/api/v1/check-update?platform=android&versionCode=23`,
      );
      const updatedJson = (await updatedCheck.json()) as {
        updateRequired: boolean;
        latestVersion: { code: number };
      };
      assert.equal(updatedJson.updateRequired, true);
      assert.equal(updatedJson.latestVersion.code, 24);
    } finally {
      await srv.close();
    }
  });
});
