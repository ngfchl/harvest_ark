import { url } from '@kit.ArkTS';
type JsonMap = Record<string, Object>;

export const YAOWAN_AUTH_BASE_URL = 'https://www.invites.fun/';
export const YAOWAN_AUTH_ENDPOINT = 'https://www.invites.fun/api/token';

export class SiteAuthResult {
  token: string = '';
  uid: string = '';

  get found(): boolean {
    return !!(this.token || this.uid);
  }
}

function decode(value: Object): Object {
  if (typeof value !== 'string') return value;
  const text = value.trim();
  if (!text || (!text.startsWith('{') && !text.startsWith('['))) return value;
  try {
    return JSON.parse(text) as Object;
  } catch {
    return value;
  }
}

export function findAuthValue(data: Object, keys: string[]): string {
  const value = decode(data);
  if (Array.isArray(value)) {
    for (const item of value as Object[]) {
      const found = findAuthValue(item, keys);
      if (found) return found;
    }
    return '';
  }
  if (!value || typeof value !== 'object') return '';
  const row = value as JsonMap;
  for (const key of Object.keys(row)) {
    if (keys.some(candidate => candidate.toLowerCase() === key.toLowerCase())) {
      const found = String(row[key] ?? '').trim();
      if (found) return found;
    }
  }
  for (const key of Object.keys(row)) {
    const found = findAuthValue(row[key], keys);
    if (found) return found;
  }
  return '';
}

export function parseSiteAuthResponse(data: Object): SiteAuthResult {
  const result = new SiteAuthResult();
  result.token = findAuthValue(data, ['token', 'access_token', 'api_token']);
  result.uid = findAuthValue(data, ['uid', 'userId', 'user_id', 'id']);
  return result;
}

export function authResponseMessage(data: Object): string {
  return findAuthValue(data, ['message', 'msg', 'error']);
}

function hostname(value: string): string {
  try {
    return url.URL.parseURL(value).hostname.toLowerCase();
  } catch {
    return '';
  }
}

export function siteMatchesYaowan(row: JsonMap): boolean {
  const baseHost = hostname(YAOWAN_AUTH_BASE_URL);
  const rootHost = baseHost.startsWith('www.') ? baseHost.substring(4) : baseHost;
  const site = String(row['site'] ?? '').trim().toLowerCase();
  const name = String(row['name'] ?? '').trim().toLowerCase();
  const mirror = String(row['mirror'] ?? '').trim().toLowerCase();
  const rawUrl = row['url'];
  const urls = Array.isArray(rawUrl) ? (rawUrl as Object[]).map(value => String(value)) : [String(rawUrl ?? '')];
  if (site === baseHost || name === baseHost || site.includes(baseHost) || site === rootHost || name === rootHost) return true;
  return [mirror].concat(urls).some(value => {
    const host = hostname(value);
    const hostRoot = host.startsWith('www.') ? host.substring(4) : host;
    return !!host && (host === baseHost || hostRoot === rootHost || host.endsWith('.' + rootHost));
  });
}

export function matchingYaowanSites(raw: Object): JsonMap[] {
  if (!Array.isArray(raw)) return [];
  return (raw as JsonMap[]).filter(row => !!row && typeof row === 'object' && Number(row['id'] ?? 0) > 0 &&
    siteMatchesYaowan(row));
}

export function siteAuthUpdatePayload(row: JsonMap, token: string, uid: string): JsonMap {
  const payload: JsonMap = {};
  for (const key of Object.keys(row)) {
    if (!['created_at', 'updated_at', 'status', 'sign_info', 'latest_state', 'latest_sign_info',
      'latest_active', 'latest_state_date', 'latest_sign_info_date'].includes(key)) payload[key] = row[key];
  }
  payload['authkey'] = token;
  if (uid) payload['user_id'] = uid;
  return payload;
}
