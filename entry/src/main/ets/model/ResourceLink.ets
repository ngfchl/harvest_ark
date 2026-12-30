import { url } from '@kit.ArkTS';

function safeURL(value: string, base: string = ''): url.URL | null {
  const text = value.trim();
  if (!text || /[\u0000-\u001f\\]/.test(text)) return null;
  try {
    const parsed = url.URL.parseURL(text, base || undefined);
    if (!['http:', 'https:'].includes(parsed.protocol) || !parsed.hostname || parsed.username || parsed.password) return null;
    return parsed;
  } catch {
    return null;
  }
}

function originOf(parsed: url.URL): string {
  return parsed.protocol.toLowerCase() + '//' + parsed.host.toLowerCase();
}

export function resolveResourceDetail(existing: string, base: string, template: string, tid: string,
  allowedBases: string[] = []): string {
  const baseURL = safeURL(base);
  const bases = [base].concat(allowedBases).map(value => safeURL(value)).filter(value => value !== null) as url.URL[];
  const allowed = bases.map(value => originOf(value));
  const candidate = existing.trim() || template.trim();
  if (!candidate) return '';
  if (!existing.trim() && candidate.includes('{}') && !tid.trim()) return '';
  const filled = candidate.replace(/\{(?:tid|id)?\}/g, encodeURIComponent(tid.trim()));
  const parsed = safeURL(filled, baseURL?.href ?? '');
  if (!parsed) return '';
  const parsedOrigin = originOf(parsed);
  if (!baseURL) return existing.trim() ? parsed.href : '';
  if (!allowed.includes(parsedOrigin)) return '';
  if (parsedOrigin === originOf(baseURL)) return parsed.href;
  return originOf(baseURL) + parsed.pathname + parsed.search + parsed.hash;
}
