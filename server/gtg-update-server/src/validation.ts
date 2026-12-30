export const PLATFORMS = ['android', 'ios'] as const;
export type PlatformName = (typeof PLATFORMS)[number];

export const UPDATE_TYPES = ['NONE', 'OPTIONAL', 'FORCE'] as const;
export type UpdateType = (typeof UPDATE_TYPES)[number];

export interface PlatformVersionConfig {
  versionCode: number;
  versionName: string;
  updateType: UpdateType;
  title: string;
  message: string;
  storeUrl: string;
  maintenance: {
    isActive: boolean;
    message: string;
  };
}

export type VersionsMap = Record<PlatformName, PlatformVersionConfig>;

const SEMVER_PATTERN = /^\d+\.\d+\.\d+(?:-[0-9A-Za-z.-]+)?$/;
const POSITIVE_INT_PATTERN = /^\d+$/;

function isPlainObject(value: unknown): value is Record<string, unknown> {
  return typeof value === 'object' && value !== null && !Array.isArray(value);
}

function isNonEmptyString(value: unknown, maxLen: number): value is string {
  return (
    typeof value === 'string' && value.trim().length > 0 && value.length <= maxLen
  );
}

function isIntInRange(value: unknown, min: number, max: number): value is number {
  return (
    typeof value === 'number' &&
    Number.isSafeInteger(value) &&
    value >= min &&
    value <= max
  );
}

function isValidStoreUrl(platform: PlatformName, raw: string): boolean {
  let parsed: URL;
  try {
    parsed = new URL(raw);
  } catch {
    return false;
  }

  if (parsed.protocol !== 'https:') return false;
  if (platform === 'android') {
    return (
      parsed.hostname === 'play.google.com' &&
      parsed.pathname.startsWith('/store/apps/details') &&
      parsed.searchParams.has('id')
    );
  }
  return parsed.hostname === 'apps.apple.com';
}

export function parseUpdateQuery(
  query: Record<string, unknown>,
): { ok: true; platform: PlatformName; versionCode: number } | { ok: false; error: string } {
  const platform = query.platform;
  const versionCodeRaw = query.versionCode;

  if (
    typeof platform !== 'string' ||
    !(PLATFORMS as readonly string[]).includes(platform)
  ) {
    return { ok: false, error: 'platform must be android or ios' };
  }

  if (
    typeof versionCodeRaw !== 'string' ||
    !POSITIVE_INT_PATTERN.test(versionCodeRaw)
  ) {
    return { ok: false, error: 'versionCode must be a positive integer' };
  }

  const versionCode = Number(versionCodeRaw);
  if (!Number.isSafeInteger(versionCode) || versionCode <= 0) {
    return { ok: false, error: 'versionCode must be a positive integer' };
  }

  return { ok: true, platform: platform as PlatformName, versionCode };
}

export function validateVersionsPayload(
  body: unknown,
): { ok: true; value: VersionsMap } | { ok: false; error: string } {
  if (!isPlainObject(body)) {
    return { ok: false, error: 'Request body must be a JSON object' };
  }

  const result: Partial<VersionsMap> = {};

  for (const platform of PLATFORMS) {
    if (!Object.hasOwn(body, platform)) {
      return { ok: false, error: `Missing config for platform: ${platform}` };
    }

    const entry = body[platform];
    if (!isPlainObject(entry)) {
      return { ok: false, error: `${platform} must be an object` };
    }

    const {
      versionCode,
      versionName,
      updateType,
      title,
      message,
      storeUrl,
      maintenance,
    } = entry;

    if (!isIntInRange(versionCode, 1, 2_147_483_647)) {
      return { ok: false, error: `${platform}.versionCode must be a positive integer` };
    }
    if (!isNonEmptyString(versionName, 40) || !SEMVER_PATTERN.test(versionName)) {
      return { ok: false, error: `${platform}.versionName must be valid semver` };
    }
    if (
      typeof updateType !== 'string' ||
      !(UPDATE_TYPES as readonly string[]).includes(updateType)
    ) {
      return {
        ok: false,
        error: `${platform}.updateType must be NONE, OPTIONAL, or FORCE`,
      };
    }
    if (!isNonEmptyString(title, 120)) {
      return { ok: false, error: `${platform}.title must be a non-empty string` };
    }
    if (!isNonEmptyString(message, 500)) {
      return { ok: false, error: `${platform}.message must be a non-empty string` };
    }
    if (!isNonEmptyString(storeUrl, 300) || !isValidStoreUrl(platform, storeUrl)) {
      return {
        ok: false,
        error: `${platform}.storeUrl must be a valid https store URL`,
      };
    }

    if (!isPlainObject(maintenance)) {
      return { ok: false, error: `${platform}.maintenance must be an object` };
    }
    if (typeof maintenance.isActive !== 'boolean') {
      return { ok: false, error: `${platform}.maintenance.isActive must be boolean` };
    }
    if (typeof maintenance.message !== 'string' || maintenance.message.length > 500) {
      return { ok: false, error: `${platform}.maintenance.message must be a string` };
    }

    result[platform] = {
      versionCode,
      versionName,
      updateType: updateType as UpdateType,
      title: title.trim(),
      message: message.trim(),
      storeUrl: storeUrl.trim(),
      maintenance: {
        isActive: maintenance.isActive,
        message: maintenance.message.trim(),
      },
    };
  }

  return { ok: true, value: result as VersionsMap };
}
