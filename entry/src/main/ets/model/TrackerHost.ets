import { url } from '@kit.ArkTS';

/** 将 announce、URL、端口和 www 前缀统一为可用于匹配和展示的主机名。 */
export function canonicalTrackerHost(value: string): string {
  let text = value.trim().toLowerCase().replace(/^\*+\./, '');
  if (!text) return '';
  try {
    const parsed = url.URL.parseURL(text.includes('://') ? text : 'https://' + text);
    text = parsed.hostname || text;
  } catch {
    text = text.split(/[/?#]/)[0].split('@').pop() ?? '';
    if (!text.startsWith('[')) text = text.replace(/:\d+$/, '');
  }
  text = text.replace(/^www\./, '').replace(/^\.+|\.+$/g, '');
  return text;
}

export function trackerHostAliases(value: string): string[] {
  const host = canonicalTrackerHost(value);
  if (!host) return [];
  const labels = host.split('.').filter(label => !!label);
  const result: string[] = [];
  const add = (text: string): void => {
    const normalized = text.toLowerCase().replace(/[^a-z0-9]/g, '');
    if (normalized.length >= 3 && !result.includes(normalized)) result.push(normalized);
  };
  labels.forEach(label => add(label));
  if (labels.length >= 2) add(labels[labels.length - 2]);
  return result;
}

export function registrableTrackerDomain(value: string): string {
  const labels = canonicalTrackerHost(value).split('.').filter(label => !!label);
  if (labels.length < 2) return '';
  const twoLevel = ['co.uk', 'org.uk', 'com.cn', 'net.cn', 'org.cn', 'com.au', 'co.jp'];
  const suffix = labels.slice(-2).join('.');
  if (twoLevel.includes(suffix) && labels.length >= 3) return labels.slice(-3).join('.');
  return labels.slice(-2).join('.');
}
