import { browserOrigin, SiteConfig } from './SiteConfig';
import { SearchTorrent } from './SearchModels';
import { ModelsSafe, SiteInfo } from './Models';

type JsonMap = Record<string, Object>;

export class BrowserProfileMetric {
  key: string;
  label: string;
  value: string;
  rawValue: string;
  group: string;
  constructor(key: string, label: string, value: string, group: string = '账号', rawValue: string = '') {
    this.key = key;
    this.label = label;
    this.value = value;
    this.rawValue = rawValue || value;
    this.group = group;
  }
}

export class BrowserBonusItem {
  name: string = '';
  cost: number = 0;
  optionValue: string = '';
  formAction: string = '';
  buttonText: string = '';
  disabled: boolean = false;
  hiddenInputs: Record<string, string> = {};
}

export class BrowserBonusPage {
  currentBonus: number = 0;
  items: BrowserBonusItem[] = [];
}

function cleanJson(raw: string): string {
  let value = raw.trim();
  if (value.startsWith('"') && value.endsWith('"')) {
    try {
      const parsed = JSON.parse(value) as Object;
      if (typeof parsed === 'string') value = parsed;
    } catch {}
  }
  return value;
}

export function browserJson(raw: string): Object | null {
  try {
    return JSON.parse(cleanJson(raw)) as Object;
  } catch {
    return null;
  }
}

export function profileSpecs(config: SiteConfig): BrowserProfileMetric[] {
  return [
    new BrowserProfileMetric('username', '用户名', config.rule('my_username_rule')),
    new BrowserProfileMetric('email', '邮箱', config.rule('my_email_rule')),
    new BrowserProfileMetric('uid', 'UID', config.rule('my_uid_rule')),
    new BrowserProfileMetric('passkey', 'Passkey', config.rule('my_passkey_rule')),
    new BrowserProfileMetric('time_join', '注册时间', config.rule('my_time_join_rule'), '时间'),
    new BrowserProfileMetric('latest_active', '最后活动', config.rule('my_latest_active_rule'), '时间'),
    new BrowserProfileMetric('level', '等级', config.rule('my_level_rule')),
    new BrowserProfileMetric('uploaded', '上传量', config.rule('my_uploaded_rule'), '流量'),
    new BrowserProfileMetric('downloaded', '下载量', config.rule('my_downloaded_rule'), '流量'),
    new BrowserProfileMetric('ratio', '分享率', config.rule('my_ratio_rule')),
    new BrowserProfileMetric('bonus', '魔力值', config.rule('my_bonus_rule'), '魔力'),
    new BrowserProfileMetric('bonus_hour', '时魔', config.rule('my_per_hour_bonus_rule'), '魔力'),
    new BrowserProfileMetric('score', '积分', config.rule('my_score_rule'), '魔力'),
    new BrowserProfileMetric('invitation', '邀请', config.rule('my_invitation_rule'), '统计'),
    new BrowserProfileMetric('hr', 'HR', config.rule('my_hr_rule'), '统计'),
    new BrowserProfileMetric('leech', '下载中', config.rule('my_leech_rule'), '统计'),
    new BrowserProfileMetric('publish', '发布数', config.rule('my_publish_rule'), '统计'),
    new BrowserProfileMetric('seed', '做种数', config.rule('my_seed_rule'), '统计'),
    new BrowserProfileMetric('seed_volume', '做种量', config.rule('my_seed_vol_rule'), '统计')
  ];
}

class ProfileRule {
  key: string;
  label: string;
  group: string;
  rule: string;
  constructor(item: BrowserProfileMetric) {
    this.key = item.key;
    this.label = item.label;
    this.group = item.group;
    this.rule = item.value;
  }
}

export function profileScript(config: SiteConfig): string {
  const specs = profileSpecs(config).map((item: BrowserProfileMetric) => new ProfileRule(item));
  const encoded = JSON.stringify(specs).replace(/</g, '\\u003c');
  const pageUser = JSON.stringify(config.page('page_user')).replace(/</g, '\\u003c');
  return `(() => {
    const specs = ${encoded};
    const pageUserRule = ${pageUser};
    const clean = value => String(value || '').replace(/\\u00a0/g, ' ').replace(/\\s+/g, ' ').trim();
    const escapeRegExp = value => String(value).replace(/[.*+?^$()|[\\]{}\\\\]/g, '\\\\$&');
    const absolute = value => { try { return new URL(value, location.href).href; } catch (_) { return value; } };
    const variants = rule => {
      const raw = clean(rule);
      if (!raw) return [];
      const values = new Set([raw]);
      const removed = raw.replace(/\\/tbody(?=\\/|$)/gi, '');
      const added = raw.replace(/(\\/table(?:\\[[^\\]]+\\])?)(?=\\/tr(?:\\[[^\\]]+\\])?(?:\\/|$))/gi, '$1/tbody');
      values.add(removed); values.add(added); values.add(added.replace(/\\/tbody(?=\\/|$)/gi, ''));
      return Array.from(values);
    };
    const nodeValue = (node, key) => {
      if (!node) return '';
      if (node.nodeType === Node.ATTRIBUTE_NODE || node.nodeType === Node.TEXT_NODE || node.nodeType === Node.CDATA_SECTION_NODE)
        return clean(node.nodeValue);
      if (key === 'uid' && node.getAttribute) return clean(node.getAttribute('href') || node.href || node.textContent);
      if (node.tagName === 'IMG') return clean(node.getAttribute('alt') || node.getAttribute('title') || node.getAttribute('src'));
      return clean(node.textContent || node.innerText || node.value);
    };
    const evaluate = (rule, key) => {
      for (const candidate of variants(rule)) {
        try {
          const result = document.evaluate(candidate, document, null, XPathResult.ANY_TYPE, null);
          if (result.resultType === XPathResult.STRING_TYPE) {
            const text = clean(result.stringValue); if (text) return text;
          } else if (result.resultType === XPathResult.NUMBER_TYPE) {
            if (Number.isFinite(result.numberValue)) return String(result.numberValue);
          } else {
            const node = result.singleNodeValue || (result.iterateNext && result.iterateNext());
            const text = nodeValue(node, key); if (text) return text;
          }
        } catch (_) {}
        try {
          const result = document.evaluate(candidate, document, null, XPathResult.ORDERED_NODE_SNAPSHOT_TYPE, null);
          const values = [];
          for (let i = 0; i < result.snapshotLength; i++) values.push(nodeValue(result.snapshotItem(i), key));
          const text = clean(values.filter(Boolean).join(' ')); if (text) return text;
        } catch (_) {}
      }
      return '';
    };
    const numeric = value => {
      const text = clean(value);
      if (/[,].*[.]|[,].*\d{3}/.test(text) && /,/.test(text)) return text.replace(/,/g, '');
      return /^-?\\d{1,3}(,\\d{3})+(\\.\\d+)?$/.test(text) ? text.replace(/,/g, '') : text.replace(/,/g, '.');
    };
    const numberText = value => {
      const match = clean(value).match(/-?\\d[\\d,]*(?:\\.\\d+)?/);
      return match ? numeric(match[0]) : '';
    };
    const uidFromText = source => {
      const raw = clean(source);
      if (/^\\d+$/.test(raw)) return raw;
      const candidates = [raw, location.href];
      document.querySelectorAll('a[href]').forEach(a => candidates.push(a.href));
      if (pageUserRule.includes('{}')) {
        const marker = '__HARVEST_UID__';
        const targetText = absolute(pageUserRule.replace('{}', marker));
        try {
          const target = new URL(targetText);
          for (const candidate of candidates) {
            try {
              const current = new URL(absolute(candidate));
              for (const entry of target.searchParams.entries()) {
                if (entry[1] === marker && current.searchParams.get(entry[0])) return decodeURIComponent(current.searchParams.get(entry[0]));
              }
            } catch (_) {}
            const pattern = new RegExp('^' + escapeRegExp(targetText).replace(escapeRegExp(marker), '([^/?#&]+)'));
            const match = absolute(candidate).match(pattern);
            if (match && match[1]) return decodeURIComponent(match[1]);
          }
        } catch (_) {}
      }
      try {
        const parsed = new URL(absolute(raw));
        for (const key of ['id', 'uid', 'userid', 'user_id']) {
          if (parsed.searchParams.get(key) && /^\\d+$/.test(parsed.searchParams.get(key))) return parsed.searchParams.get(key);
        }
        const path = parsed.pathname.match(/(?:user|uid|details)[^\\d]*(\\d+)/i);
        if (path) return path[1];
      } catch (_) {}
      const query = raw.match(/[?&](?:id|uid|userid)=(\\d+)/i);
      return query ? query[1] : '';
    };
    const collapseRepeat = text => {
      const words = text.split(' ');
      if (words.length > 1 && words.every(word => word === words[0])) return words[0];
      const half = Math.floor(text.length / 2);
      if (text.length % 2 === 0 && half > 0 && text.slice(0, half) === text.slice(half)) return text.slice(0, half);
      return text;
    };
    const normalize = (key, value) => {
      const text = collapseRepeat(clean(value));
      if (!text) return '';
      if (key === 'uid') return uidFromText(text);
      if (key === 'username') {
        let value = text;
        for (const marker of ['[用户可用]', '[考核通过]', '用户可用', '考核通过', '修改此项', '🔴']) {
          if (value.includes(marker)) value = value.split(marker)[0];
        }
        return clean(value);
      }
      if (key === 'email') {
        const match = text.match(/[a-z0-9._%+-]+@[a-z0-9.-]+\.[a-z]{2,10}(?=[A-Z]|[^a-zA-Z]|$)/i);
        return match ? match[0] : '';
      }
      if (key === 'ratio') {
        if (/^(无限|∞)$/.test(text)) return text;
        const match = text.match(/-?\d[\d,]*(?:\.\d+)?/);
        return match ? match[0] : '';
      }
      if (key === 'level') return clean(text.replace(/_Name\\b/g, ''));
      if (['bonus', 'bonus_hour', 'score'].includes(key)) return numberText(text);
      if (['uploaded', 'downloaded', 'seed_volume'].includes(key))
        return /\\d[\\d,.]*\\s*(B|KB|MB|GB|TB|PB)\\b/i.test(text) ? text : '';
      if (['leech', 'seed', 'publish', 'hr'].includes(key)) return numberText(text);
      if (key === 'invitation') return /\\d/.test(text) ? text : '';
      if (key === 'passkey') return text.length >= 6 ? text : '';
      return text;
    };
    const fallback = key => {
      const labels = {username:['用户名','用户','username'],email:['邮箱','email'],uid:['UID','用户ID'],
        passkey:['Passkey','密钥'],level:['等级','等级名称'],uploaded:['上传量','上传'],
        downloaded:['下载量','下载'],ratio:['分享率','比率'],bonus:['魔力值','魔力'],
        score:['积分'],invitation:['邀请'],hr:['HR'],leech:['下载中'],publish:['发布数'],
        seed:['做种数','做种中'],seed_volume:['做种量','做种体积'],bonus_hour:['时魔']};
      const names = labels[key] || [];
      for (const row of document.querySelectorAll('tr,li')) {
        const cells = Array.from(row.querySelectorAll('th,td')).map(cell => clean(cell.innerText)).filter(Boolean);
        for (let i = 0; i < cells.length - 1; i++) {
          if (names.some(name => cells[i] === name || cells[i].startsWith(name + '：') || cells[i].startsWith(name + ':'))) {
            const value = clean(cells[i + 1]);
            if (normalize(key, value)) return value;
          }
        }
        const text = clean(row.innerText);
        if (!text || text.length > 100) continue;
        for (const name of names) {
          if (text.startsWith(name)) {
            const value = clean(text.slice(name.length).replace(/^[：:]/, ''));
            if (normalize(key, value)) return value;
          }
        }
      }
      if (key === 'uid') return uidFromText(location.href);
      return '';
    };
    return JSON.stringify(specs.map(spec => {
      const configured = evaluate(spec.rule, spec.key);
      const configuredValue = normalize(spec.key, configured);
      const value = configuredValue || normalize(spec.key, fallback(spec.key));
      return { key: spec.key, label: spec.label, group: spec.group, value, rawValue: value };
    }).filter(item => item.value));
  })()`;
}

function numberText(value: string): string {
  const match = /-?\d[\d,]*(?:\.\d+)?/.exec(value.trim());
  if (!match) return '';
  let text = match[0];
  if (text.includes(',') && text.includes('.')) text = text.replace(/,/g, '');
  else if (/^-?\d{1,3}(,\d{3})+(\.\d+)?$/.test(text)) text = text.replace(/,/g, '');
  else text = text.replace(/,/g, '.');
  return text;
}

function integerText(value: string): string {
  const parsed = Number(numberText(value));
  return Number.isFinite(parsed) && parsed >= 0 ? String(Math.trunc(parsed)) : '';
}

function browserBytes(value: string): number {
  const raw = value.trim();
  if (/^\d+$/.test(raw)) {
    const bytes = Number(raw);
    return Number.isFinite(bytes) ? bytes : 0;
  }
  const match = /(\d[\d,]*(?:\.\d+)?)\s*(B|KB|MB|GB|TB|PB)\b/i.exec(raw);
  if (!match) return 0;
  const number = Number(numberText(match[1]));
  const units = ['B', 'KB', 'MB', 'GB', 'TB', 'PB'];
  const index = units.indexOf(match[2].toUpperCase());
  const result = number * Math.pow(1024, index);
  return Number.isFinite(result) ? Math.trunc(result) : 0;
}

function formatBrowserBytes(value: number): string {
  if (!Number.isFinite(value) || value < 0) return '';
  const units = ['B', 'KB', 'MB', 'GB', 'TB', 'PB'];
  let amount = value;
  let index = 0;
  while (amount >= 1024 && index < units.length - 1) {
    amount /= 1024;
    index++;
  }
  return (index === 0 ? String(Math.round(amount)) : amount.toFixed(2)) + ' ' + units[index];
}

function formatProfileDate(value: string): string {
  const text = value.trim();
  if (!text) return '';
  const normalized = text.replace(/\//g, '-').replace(' ', 'T');
  const stamp = Date.parse(normalized);
  if (!Number.isFinite(stamp)) return text;
  const date = new Date(stamp);
  const pad = (n: number): string => String(n).padStart(2, '0');
  return date.getFullYear() + '-' + pad(date.getMonth() + 1) + '-' + pad(date.getDate()) + ' ' +
    pad(date.getHours()) + ':' + pad(date.getMinutes()) + ':' + pad(date.getSeconds());
}

function maskPasskey(value: string): string {
  const text = value.trim();
  return text.length <= 8 ? text : text.slice(0, 4) + '••••' + text.slice(-4);
}

export function parseProfile(raw: string, config?: SiteConfig): BrowserProfileMetric[] {
  const parsed = browserJson(raw);
  if (!Array.isArray(parsed)) return [];
  return (parsed as JsonMap[]).filter(item => !!item && typeof item === 'object').map(item => {
    const key = ModelsSafe.str(item, ['key']);
    const label = ModelsSafe.str(item, ['label']);
    const group = ModelsSafe.str(item, ['group']) || '账号';
    let rawValue = ModelsSafe.str(item, ['rawValue', 'value']).replace(/\u00a0/g, ' ').replace(/\s+/g, ' ').trim();
    let value = rawValue;
    if (key === 'uid') {
      const match = /(?:[?&](?:id|uid|userid)=|\/user(?:details)?[^0-9]*|\b)(\d+)\b/i.exec(rawValue);
      rawValue = match ? match[1] : (/^\d+$/.test(rawValue) ? rawValue : '');
      value = rawValue;
    } else if (key === 'email') {
      const match = /[a-z0-9._%+-]+@[a-z0-9.-]+\.[a-z]{2,10}(?=[A-Z]|[^a-zA-Z]|$)/i.exec(rawValue);
      rawValue = match ? match[0] : '';
      value = rawValue;
    } else if (key === 'level') {
      rawValue = rawValue.replace(/_Name\b/g, '').trim();
      value = config ? config.displayLevelName(rawValue) : rawValue;
    } else if (key === 'passkey') {
      value = maskPasskey(rawValue);
    } else if (key === 'time_join' || key === 'latest_active') {
      value = formatProfileDate(rawValue);
      rawValue = value;
    } else if (key === 'uploaded' || key === 'downloaded' || key === 'seed_volume') {
      const bytes = browserBytes(rawValue);
      rawValue = bytes > 0 ? String(bytes) : '';
      value = bytes > 0 ? formatBrowserBytes(bytes) : '';
    } else if (key === 'bonus' || key === 'bonus_hour' || key === 'score') {
      rawValue = numberText(rawValue);
      value = rawValue;
    } else if (key === 'leech' || key === 'seed' || key === 'publish' || key === 'hr') {
      rawValue = integerText(rawValue);
      value = rawValue;
    } else if (key === 'invitation') {
      const match = /(\d+)\s*(?:[/（(]\s*(\d+)\s*[）)]?)?/.exec(rawValue);
      if (match) {
        const temporary = match[2] ?? '0';
        value = '邀请 ' + match[1] + ' 个，临时邀请 ' + temporary + ' 个';
      } else {
        rawValue = '';
        value = '';
      }
    }
    return new BrowserProfileMetric(key, label, value, group, rawValue);
  }).filter(item => !!item.key && !!item.value);
}

export function profileSavePayload(metrics: BrowserProfileMetric[], cookie: string): JsonMap {
  const payload: JsonMap = {};
  const raw = (key: string): string => metrics.find(item => item.key === key)?.rawValue.trim() ?? '';
  const set = (key: string, field: string): void => { if (raw(key)) payload[field] = raw(key); };
  // mysite_mysite 只持久化账号身份字段。流量、等级和魔力属于后端采集的状态数据。
  set('username', 'username');
  set('email', 'email');
  set('uid', 'user_id');
  set('passkey', 'passkey');
  set('time_join', 'time_join');
  set('latest_active', 'latest_active');
  if (cookie.trim()) payload['cookie'] = cookie.trim();
  return payload;
}

class TorrentRules {
  rows: string;
  title: string;
  subtitle: string;
  detail: string;
  download: string;
  size: string;
  category: string;
  seeders: string;
  leechers: string;
  completers: string;
  magnet: string;
  sale: string;
  saleExpire: string;
  release: string;
  progress: string;
  hr: string;
  poster: string;
  tags: string;
  constructor(config: SiteConfig) {
    this.rows = config.rule('torrents_rule');
    this.title = config.rule('torrent_title_rule');
    this.subtitle = config.rule('torrent_subtitle_rule');
    this.detail = config.rule('torrent_detail_url_rule');
    this.download = config.rule('torrent_download_url_rule');
    this.size = config.rule('torrent_size_rule');
    this.category = config.rule('torrent_category_rule');
    this.seeders = config.rule('torrent_seeders_rule');
    this.leechers = config.rule('torrent_leechers_rule');
    this.completers = config.rule('torrent_completers_rule');
    this.magnet = config.rule('torrent_magnet_url_rule');
    this.sale = config.rule('torrent_sale_rule');
    this.saleExpire = config.rule('torrent_sale_expire_rule');
    this.release = config.rule('torrent_release_rule');
    this.progress = config.rule('torrent_progress_rule');
    this.hr = config.rule('torrent_hr_rule');
    this.poster = config.rule('torrent_poster_rule');
    this.tags = config.rule('torrent_tags_rule');
  }
}

export function torrentScript(config: SiteConfig): string {
  const rules = new TorrentRules(config);
  return `(() => {
    const rules = ${JSON.stringify(rules).replace(/</g, '\\u003c')};
    const clean = value => String(value || '').replace(/\\u00a0/g, ' ').replace(/\\s+/g, ' ').trim();
    const variants = rule => {
      const raw = clean(rule); if (!raw) return [];
      const result = new Set([raw]);
      result.add(raw.replace(/\\/tbody(?=\\/|$)/gi, ''));
      result.add(raw.replace(/(\\/table(?:\\[[^\\]]+\\])?)(?=\\/tr)/gi, '$1/tbody'));
      return Array.from(result);
    };
    const nodeValue = (node, key) => {
      if (!node) return '';
      if (node.nodeType === Node.ATTRIBUTE_NODE || node.nodeType === Node.TEXT_NODE || node.nodeType === Node.CDATA_SECTION_NODE)
        return clean(node.nodeValue);
      if (node.getAttribute) {
        if (key === 'url') return clean(node.getAttribute('href') || node.getAttribute('src') || node.href);
        if (key === 'image') return clean(node.getAttribute('src') || node.src);
        if (key === 'attribute') return clean(node.getAttribute('title') || node.getAttribute('alt') || node.getAttribute('href') || node.textContent);
      }
      return clean(node.textContent || node.innerText || node.value);
    };
    const absolute = value => { try { return value ? new URL(value, location.href).href : ''; } catch (_) { return value || ''; } };
    const evaluate = (context, rule, key) => {
      if (!rule) return '';
      for (const candidate of variants(rule)) {
        try {
          const result = document.evaluate(candidate, context, null, XPathResult.ANY_TYPE, null);
          if (result.resultType === XPathResult.STRING_TYPE) {
            const value = clean(result.stringValue); if (value) return value;
          } else {
            const node = result.singleNodeValue || (result.iterateNext && result.iterateNext());
            const value = nodeValue(node, key); if (value) return value;
          }
        } catch (_) {}
      }
      return '';
    };
    const nodes = (context, rule) => {
      if (!rule) return [];
      for (const candidate of variants(rule)) {
        try {
          const result = document.evaluate(candidate, context, null, XPathResult.ORDERED_NODE_SNAPSHOT_TYPE, null);
          const values = [];
          for (let i = 0; i < result.snapshotLength; i++) values.push(nodeValue(result.snapshotItem(i)));
          if (values.length) return values.filter(Boolean);
        } catch (_) {}
      }
      return [];
    };
    let rows = [];
    for (const rule of variants(rules.rows)) {
      try {
        const result = document.evaluate(rule, document, null, XPathResult.ORDERED_NODE_SNAPSHOT_TYPE, null);
        for (let i = 0; i < result.snapshotLength; i++) rows.push(result.snapshotItem(i));
      } catch (_) {}
      if (rows.length) break;
    }
    if (!rows.length) rows = Array.from(document.querySelectorAll('table.torrents tr')).filter(row => row.querySelector('a[href]'));
    const fallbackAnchors = rows.length ? [] : Array.from(document.querySelectorAll('a[href]')).filter(a =>
      /details?\\.php|\\/details?\\/|\\/torrent\\/\\d+|download\\.php\\?id=/i.test(a.getAttribute('href') || '') && clean(a.innerText));
    if (!rows.length) rows = fallbackAnchors;
    const result = rows.map(row => {
      const anchor = row.tagName === 'A' ? row : (row.querySelector && row.querySelector('a[href*=\"detail\"]')) ||
        (row.querySelector && row.querySelector('a[href*=\"torrent\"]')) || (row.querySelector && row.querySelector('a[href]'));
      const detailValue = evaluate(row, rules.detail, 'url') || (anchor && (anchor.href || anchor.getAttribute('href'))) || '';
      const downloadValue = evaluate(row, rules.download, 'url') || evaluate(row, rules.magnet, 'url');
      const magnetValue = evaluate(row, rules.magnet, 'url');
      const detailUrl = absolute(detailValue);
      const downloadUrl = absolute(downloadValue || magnetValue || detailUrl);
      let tid = '';
      try {
        const parsed = new URL(detailUrl || downloadUrl);
        tid = parsed.searchParams.get('id') || '';
        if (!tid) { const match = parsed.pathname.match(/(?:details?|torrent)\\/(\\d+)/i); if (match) tid = match[1]; }
      } catch (_) {}
      return {
        title: evaluate(row, rules.title) || clean(anchor && anchor.innerText),
        subtitle: evaluate(row, rules.subtitle),
        tid,
        detailUrl,
        detail_url: detailUrl,
        url: downloadUrl,
        download_url: downloadUrl,
        magnet: magnetValue,
        magnet_url: magnetValue,
        size: nodes(row, rules.size).join(' '),
        category: evaluate(row, rules.category, 'attribute'),
        seeders: evaluate(row, rules.seeders),
        leechers: evaluate(row, rules.leechers),
        completers: evaluate(row, rules.completers),
        sale: evaluate(row, rules.sale, 'attribute'),
        saleExpire: evaluate(row, rules.saleExpire, 'attribute'),
        release: evaluate(row, rules.release, 'attribute'),
        progress: evaluate(row, rules.progress, 'attribute'),
        hr: evaluate(row, rules.hr, 'attribute'),
        poster: absolute(evaluate(row, rules.poster, 'image')),
        tags: nodes(row, rules.tags)
      };
    }).filter(item => item.title && !/^(标题|类型|大小|发布时间)$/.test(item.title) && (item.detailUrl || item.url));
    const seen = new Set();
    return JSON.stringify(result.filter(item => {
      const key = item.tid || item.detailUrl || item.url || item.title;
      if (seen.has(key)) return false; seen.add(key); return true;
    }));
  })()`;
}

function torrentNumber(value: Object | undefined): number {
  if (value === undefined || value === null) return 0;
  const parsed = Number(numberText(String(value)));
  return Number.isFinite(parsed) ? parsed : 0;
}

function torrentId(raw: JsonMap, detail: string, download: string): string {
  const explicit = ModelsSafe.str(raw, ['tid', 'torrent_id', 'torrentId', 'id']).trim();
  if (explicit) return explicit;
  for (const address of [detail, download]) {
    const match = /[?&](?:id|tid)=(\d+)/i.exec(address) || /(?:details?|torrent)\/(\d+)/i.exec(address);
    if (match) return match[1];
  }
  return '';
}

function pushableBrowserTorrent(detailUrl: string, downloadUrl: string, site: SiteInfo): boolean {
  const origin = browserOrigin(site.mirror || site.url);
  const sameOrigin = (value: string): boolean => !!origin && browserOrigin(value) === origin;
  const detail = detailUrl.trim();
  const download = downloadUrl.trim();
  const detailValid = sameOrigin(detail) &&
    /(?:details?|download)\.php|[?&](?:id|tid)=\d+|\/(?:details?|torrent)\/\d+/i.test(detail);
  const downloadValid = /^magnet:/i.test(download) ||
    (sameOrigin(download) && /(?:download|torrent)\.php|[?&](?:id|tid)=\d+|\.torrent(?:[?#]|$)/i.test(download));
  return detailValid || downloadValid;
}

export function parseTorrents(raw: string, site: SiteInfo): SearchTorrent[] {
  const parsed = browserJson(raw);
  if (!Array.isArray(parsed)) return [];
  return (parsed as JsonMap[]).filter(item => !!item && typeof item === 'object').map(item => {
    const detailUrl = ModelsSafe.str(item, ['detail_url', 'detailUrl']).trim();
    const magnet = ModelsSafe.str(item, ['magnet_url', 'magnetUrl', 'magnet']).trim();
    const download = ModelsSafe.str(item, ['download_url', 'downloadUrl', 'url']).trim() || magnet || detailUrl;
    const normalized: JsonMap = {
      'site': site.site,
      'site_name': site.nickname || site.site,
      'site_id': site.site,
      'tid': torrentId(item, detailUrl, download),
      'title': ModelsSafe.str(item, ['title', 'name']),
      'subtitle': ModelsSafe.str(item, ['subtitle']),
      'category': ModelsSafe.str(item, ['category']),
      'size': browserBytes(ModelsSafe.str(item, ['size'])),
      'seeders': torrentNumber(item['seeders']),
      'leechers': torrentNumber(item['leechers']),
      'completers': torrentNumber(item['completers']),
      'download_url': download,
      'magnet_url': magnet,
      'detail_url': detailUrl,
      'published': ModelsSafe.str(item, ['published', 'release']),
      'sale': ModelsSafe.str(item, ['sale']),
      'saleExpire': ModelsSafe.str(item, ['saleExpire', 'sale_expire']),
      'poster': ModelsSafe.str(item, ['poster']),
      'progress': torrentNumber(item['progress']),
      'tags': ModelsSafe.strList(item, ['tags']),
      'is_hr': /^(?:1|true|yes|hr|是)$/i.test(ModelsSafe.str(item, ['hr']).trim())
    };
    const torrent = SearchTorrent.fromJson(normalized, site.site);
    torrent.cookie = site.cookie;
    return torrent;
  }).filter(item => !!item.title && pushableBrowserTorrent(item.detailUrl, item.url, site));
}

export function torrentDetailScript(config: SiteConfig): string {
  const rules: Record<string, string> = {};
  rules['title'] = config.rule('detail_title_rule');
  rules['subtitle'] = config.rule('detail_subtitle_rule');
  rules['download'] = config.rule('detail_download_url_rule');
  rules['size'] = config.rule('detail_size_rule');
  rules['category'] = config.rule('detail_category_rule');
  rules['count'] = config.rule('detail_count_files_rule');
  rules['hash'] = config.rule('detail_hash_rule');
  rules['sale'] = config.rule('detail_free_rule');
  rules['saleExpire'] = config.rule('detail_free_expire_rule');
  rules['douban'] = config.rule('detail_douban_rule');
  rules['imdb'] = config.rule('detail_imdb_rule');
  rules['poster'] = config.rule('detail_poster_rule');
  rules['tags'] = config.rule('detail_tags_rule');
  rules['hr'] = config.rule('detail_hr_rule');
  return `(() => {
    const rules = ${JSON.stringify(rules).replace(/</g, '\\u003c')};
    const clean = value => String(value || '').replace(/\\u00a0/g, ' ').replace(/\\s+/g, ' ').trim();
    const nodeValue = (node, key) => {
      if (!node) return '';
      if (node.nodeType === Node.ATTRIBUTE_NODE || node.nodeType === Node.TEXT_NODE || node.nodeType === Node.CDATA_SECTION_NODE)
        return clean(node.nodeValue);
      if (key === 'url' && node.getAttribute) return clean(node.getAttribute('href') || node.href);
      if (key === 'image' && node.getAttribute) return clean(node.getAttribute('src') || node.src);
      return clean(node.textContent || node.innerText || node.value);
    };
    const absolute = value => { try { return value ? new URL(value, location.href).href : ''; } catch (_) { return value || ''; } };
    const evaluate = (rule, key) => {
      if (!rule) return '';
      try {
        const result = document.evaluate(rule, document, null, XPathResult.ANY_TYPE, null);
        if (result.resultType === XPathResult.STRING_TYPE) return clean(result.stringValue);
        const node = result.singleNodeValue || (result.iterateNext && result.iterateNext());
        return nodeValue(node, key);
      } catch (_) { return ''; }
    };
    const all = rule => {
      if (!rule) return [];
      try {
        const result = document.evaluate(rule, document, null, XPathResult.ORDERED_NODE_SNAPSHOT_TYPE, null);
        const values = [];
        for (let i = 0; i < result.snapshotLength; i++) values.push(nodeValue(result.snapshotItem(i)));
        return values.filter(Boolean);
      } catch (_) { return []; }
    };
    const title = evaluate(rules.title) || clean(document.querySelector('h1') && document.querySelector('h1').innerText);
    const download = absolute(evaluate(rules.download, 'url'));
    return JSON.stringify({
      title, subtitle: evaluate(rules.subtitle), detailUrl: location.href, detail_url: location.href,
      url: download || location.href, download_url: download, magnet_url: download,
      size: evaluate(rules.size), category: evaluate(rules.category), files: evaluate(rules.count),
      hash: evaluate(rules.hash), sale: evaluate(rules.sale), saleExpire: evaluate(rules.saleExpire),
      douban: absolute(evaluate(rules.douban, 'url')), imdb: absolute(evaluate(rules.imdb, 'url')),
      poster: absolute(evaluate(rules.poster, 'image')), hr: evaluate(rules.hr, 'attribute'),
      tags: all(rules.tags), seeders: '', leechers: '', completers: ''
    });
  })()`;
}

export function parseTorrentDetail(raw: string, site: SiteInfo): SearchTorrent | null {
  const parsed = browserJson(raw);
  if (!parsed || typeof parsed !== 'object' || Array.isArray(parsed)) return null;
  const list = parseTorrents(JSON.stringify([parsed]), site);
  return list.length ? list[0] : null;
}

export function localStorageScript(): string {
  return `(() => {
    const result = {};
    try {
      for (let i = 0; i < window.localStorage.length; i++) {
        const key = window.localStorage.key(i);
        if (key !== null) result[key] = window.localStorage.getItem(key) || '';
      }
    } catch (_) {}
    return JSON.stringify(result);
  })()`;
}

export function bonusScript(config: SiteConfig = new SiteConfig({}), expectedBonus: number = 0): string {
  const configuredActions = JSON.stringify(config.configuredBuyActions()).replace(/</g, '\\u003c');
  const configuredPage = JSON.stringify(config.buyPage()).replace(/</g, '\\u003c');
  const bonusRule = JSON.stringify(config.rule('my_bonus_rule')).replace(/</g, '\\u003c');
  const expected = JSON.stringify(expectedBonus);
  return `(() => {
    const configuredActions = ${configuredActions};
    const configuredPage = ${configuredPage};
    const bonusRule = ${bonusRule};
    const clean = value => String(value || '').replace(/\\u00a0/g, ' ').replace(/\\s+/g, ' ').trim();
    const number = value => {
      const match = String(value || '').replace(/,/g, '').match(/[\\d.]+/);
      return match ? Number(match[0]) : 0;
    };
    const numberText = value => {
      const match = clean(value).match(/-?\\d[\\d,]*(?:\\.\\d+)?/);
      return match ? match[0].replace(/,/g, '') : '';
    };
    const expectedBonus = ${expected};
    let currentBonus = 0;
    if (bonusRule) {
      const ruleVariants = [bonusRule, bonusRule.replace(/\\/tbody(?=\\/|$)/gi, '')];
      for (const rule of ruleVariants) {
        try {
          const result = document.evaluate(rule, document, null, XPathResult.ANY_TYPE, null);
          let text = '';
          if (result.resultType === XPathResult.STRING_TYPE) text = clean(result.stringValue);
          else if (result.resultType === XPathResult.NUMBER_TYPE && Number.isFinite(result.numberValue)) text = String(result.numberValue);
          else {
            const node = result.singleNodeValue || (result.iterateNext && result.iterateNext());
            text = clean(node && (node.nodeValue || node.textContent || node.innerText));
          }
          const value = Number(numberText(text));
          if (Number.isFinite(value) && value > 0) { currentBonus = value; break; }
        } catch (_) {}
      }
    }
    if (expectedBonus > 0 && (currentBonus <= 0 || Math.abs(currentBonus - expectedBonus) > Math.max(1, expectedBonus * 0.1))) {
      currentBonus = 0;
    }
    const balanceAnchor = document.querySelector('a[href="mybonus.php"]');
    if (!currentBonus && balanceAnchor) currentBonus = Number(numberText(balanceAnchor.textContent || balanceAnchor.innerText));
    const body = clean(document.body && (document.body.textContent || document.body.innerText));
    const balance = document.querySelector('#self_bonus,.bonus-shop__balance-value,[class*="balance-value"],[class*="balance"] [class*="value"]');
    if (!currentBonus && balance) currentBonus = Number(numberText(balance.textContent || balance.innerText));
    if (!currentBonus) {
      const match = body.match(/([\\d,]+\\.?\\d*)\\s*(魔力|bonus|karma|积分|爆米花|幸运星|猫粮|啤酒瓶|电力值|电力)/i) ||
        body.match(/(魔力|bonus|karma|积分|爆米花|幸运星|猫粮|啤酒瓶|电力值|电力)[：:\\s]*([\\d,]+\\.?\\d*)/i) ||
        body.match(/(?:当前|可用)[：:\\s]*([\\d,]+\\.?\\d*)/i) ||
        body.match(/当前[^\\d]{0,12}([\\d,]+\\.?\\d*)/i) ||
        body.match(/(?:魔力值|魔力|bonus|karma)[^\\d]{0,12}([\\d,]+\\.?\\d*)/i);
      if (match) currentBonus = Number(numberText(match[1] || match[2]));
    }
    const items = [];
    const seen = new Set();
    const extractName = el => {
      if (!el) return '';
      const heading = el.querySelector('h1,h2,h3,h4,[class*="title"],[class*="name"]');
      if (heading) { const value = clean((heading.textContent || heading.innerText)); if (value.length <= 100) return value; }
      const strong = el.querySelector('b,strong');
      if (strong) { const value = clean((strong.textContent || strong.innerText)); if (value.length <= 80) return value; }
      return '';
    };
    const extractCost = el => {
      if (!el) return 0;
      const price = el.querySelector('.mybonus-exchange-card__points span,.mybonus-exchange-card__points strong,[class*="price"],[class*="cost"]');
      if (price) { const value = number((price.textContent || price.innerText)); if (value > 0) return value; }
      let lastNumber = 0;
      for (const td of el.querySelectorAll('td')) {
        if (td.querySelector('input[name="option"]')) continue;
        const text = clean(td.textContent || td.innerText);
        if (/^[\d,.\s]+$/.test(text) && /\d/.test(text)) lastNumber = Number(numberText(text));
      }
      if (lastNumber > 0) return lastNumber;
      const text = clean(el.textContent || el.innerText);
      const match = text.match(/([\\d,]+\\.?\\d*)\\s*(Points?|魔力|bonus|karma|爆米花|积分|憨豆|啤酒瓶|电力值|电力)/i) ||
        text.match(/(魔力|bonus|karma|积分|爆米花|憨豆|啤酒瓶|电力值|电力)[：:\\s]*([\\d,]+\\.?\\d*)/i);
      return match ? Number(numberText(match[1] || match[2])) : 0;
    };
    const isExchangeForm = form => {
      const action = clean(form.getAttribute('action')).toLowerCase();
      const method = clean(form.getAttribute('method')).toLowerCase();
      const button = form.querySelector('input[type="submit"],button[type="submit"]');
      const text = clean(button && (button.value || button.innerText)).toLowerCase();
      if (method && !['post', 'get'].includes(method) && !/exchange|buy|bonus/.test(action)) return false;
      return /exchange|buy|bonus/.test(action) || /兑换|购买|exchange|buy/.test(text);
    };
    const addItem = (form, option, container, forcedName) => {
      if (!option || !option.value || seen.has(option.value)) return;
      const button = form.querySelector('input[type="submit"],button[type="submit"]') ||
        (container && container.querySelector && container.querySelector('input[type="submit"],button[type="submit"]'));
      const hiddenInputs = {};
      form.querySelectorAll('input[type="hidden"]').forEach(input => { if (input.name) hiddenInputs[input.name] = input.value; });
      hiddenInputs['option'] = option.value;
      const name = forcedName || extractName(container || form) || clean((container || form).textContent || (container || form).innerText).slice(0, 100);
      const cost = extractCost(container || form);
      seen.add(option.value);
      items.push({ name, cost, optionValue: option.value,
        formAction: clean(form.getAttribute('action')) || configuredPage || '?action=exchange',
        buttonText: clean(button && (button.value || button.innerText)), disabled: !!(button && button.disabled), hiddenInputs });
    };
    document.querySelectorAll('form.mybonus-exchange-card,form[class*="mybonus-exchange-card"],form.bonus-card').forEach(form => {
      const option = form.querySelector('input[name="option"]');
      if (option) addItem(form, option, form, '');
    });
    document.querySelectorAll('form').forEach(form => {
      const option = form.querySelector('input[name="option"]');
      if (!option || !isExchangeForm(form)) return;
      const container = form.closest('tr,.bonus-card,[class*="exchange-card"]') || form;
      addItem(form, option, container, '');
    });
    document.querySelectorAll('tr').forEach(row => {
      const form = row.querySelector('form');
      if (!form) return;
      let option = row.querySelector('input[name="option"]');
      if (!option) {
        const first = clean(row.querySelector('td') && row.querySelector('td').innerText);
        if (/^\\d+$/.test(first)) {
          option = document.createElement('input'); option.name = 'option'; option.value = first;
        }
      }
      if (option && (isExchangeForm(form) || configuredActions)) addItem(form, option, row, '');
    });
    for (const name of Object.keys(configuredActions)) {
      const optionValue = String(configuredActions[name]);
      if (!optionValue || seen.has(optionValue)) continue;
      let matched = false;
      document.querySelectorAll('form').forEach(form => {
        if (matched) return;
        const option = form.querySelector('input[name="option"]');
        if (option && option.value === optionValue) {
          addItem(form, option, form.closest('tr') || form, name); matched = true;
        }
      });
      if (!matched) {
        const row = Array.from(document.querySelectorAll('tr')).find(tr => clean(tr.textContent || tr.innerText).includes(name));
        const form = row && row.querySelector('form');
        if (form) {
          const option = document.createElement('input'); option.name = 'option'; option.value = optionValue;
          addItem(form, option, row, name);
        } else {
          const rowText = clean(row && (row.textContent || row.innerText));
          const disabled = /需要更多魔力值|分享率已很高/.test(rowText) || !!(row && row.querySelector('button:disabled,input:disabled'));
          items.push({ name, cost: extractCost(row), optionValue, formAction: configuredPage || '?action=exchange',
            buttonText: '兑换', disabled, hiddenInputs: { option: optionValue } });
        }
      }
    }
    return JSON.stringify({ currentBonus, items });
  })()`;
}

export function parseBonusPage(raw: string): BrowserBonusPage | null {
  const parsed = browserJson(raw);
  if (!parsed || typeof parsed !== 'object' || Array.isArray(parsed)) return null;
  const record = parsed as JsonMap;
  const page = new BrowserBonusPage();
  page.currentBonus = ModelsSafe.number(record, ['currentBonus']);
  const items = record['items'];
  if (Array.isArray(items)) {
    page.items = (items as JsonMap[]).filter(item => !!item && typeof item === 'object').map(item => {
      const value = new BrowserBonusItem();
      value.name = ModelsSafe.str(item, ['name']);
      value.cost = ModelsSafe.number(item, ['cost']);
      value.optionValue = ModelsSafe.str(item, ['optionValue']);
      value.formAction = ModelsSafe.str(item, ['formAction']);
      value.buttonText = ModelsSafe.str(item, ['buttonText']);
      value.disabled = ModelsSafe.bool(item, ['disabled']);
      const hidden = item['hiddenInputs'];
      if (hidden && typeof hidden === 'object' && !Array.isArray(hidden)) {
        Object.keys(hidden as JsonMap).forEach(key => value.hiddenInputs[key] = String((hidden as JsonMap)[key] ?? ''));
      }
      return value;
    }).filter(item => !!item.name && item.cost >= 0 && !item.disabled && !/赠送|慈善|消除|头衔|免费|置顶|h&r/i.test(item.name));
  }
  return page;
}

export function bonusSubmitScript(item: BrowserBonusItem): string {
  const inputs: Record<string, string> = {};
  Object.keys(item.hiddenInputs).forEach(key => inputs[key] = item.hiddenInputs[key]);
  inputs['option'] = item.optionValue;
  return `(() => {
    try {
      const optionValue = ${JSON.stringify(item.optionValue)};
      const action = ${JSON.stringify(item.formAction)};
      const inputs = ${JSON.stringify(inputs)};
      const sameOrigin = value => { try { return new URL(value || location.href, location.href).origin === location.origin; } catch (_) { return false; } };
      const matches = form => {
        for (const key of Object.keys(inputs)) {
          const input = form.querySelector('input[name="' + key.replace(/"/g, '\\\\"') + '"]');
          if (!input || input.value !== inputs[key]) return false;
        }
        return true;
      };
      for (const form of document.querySelectorAll('form')) {
        const button = form.querySelector('input[type="submit"],button[type="submit"]');
        if (button && !button.disabled && (matches(form) || (form.querySelector('input[name="option"]') || {}).value === optionValue)) {
          button.click(); return 'submitted';
        }
      }
      if (!sameOrigin(action)) return 'error: invalid exchange address';
      const form = document.createElement('form'); form.method = 'POST'; form.action = action || '?action=exchange';
      for (const key of Object.keys(inputs)) {
        const input = document.createElement('input'); input.type = 'hidden'; input.name = key; input.value = inputs[key]; form.appendChild(input);
      }
      document.body.appendChild(form); form.submit(); return 'submitted';
    } catch (error) { return 'error: ' + error.message; }
  })()`;
}
