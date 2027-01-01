import { ModelsSafe, SiteInfo } from './Models';
import { url } from '@kit.ArkTS';
import { redactLog } from './Redaction';
import { SearchTorrent } from './SearchModels';

type JsonMap = Record<string, Object>;

export class DownloadCategory {
  name: string = '';
  path: string = '';

  static parse(raw: Object): DownloadCategory[] {
    if (!raw || typeof raw !== 'object') {
      return [];
    }
    const entries = raw as JsonMap;
    const categories: DownloadCategory[] = [];
    for (const key of Object.keys(entries)) {
      const value = entries[key];
      const category = new DownloadCategory();
      if (value && typeof value === 'object') {
        const data = value as JsonMap;
        category.name = ModelsSafe.str(data, ['name', 'category']) || (Array.isArray(raw) ? '' : key);
        category.path = ModelsSafe.str(data, ['savePath', 'save_path']);
      } else if (Array.isArray(raw)) {
        category.name = String(value ?? '');
      } else {
        category.name = key;
        category.path = String(value ?? '');
      }
      if (category.name && !categories.some(item => item.name === category.name)) {
        categories.push(category);
      }
    }
    return categories;
  }
}

export function tagNames(raw: Object): string[] {
  if (!Array.isArray(raw)) {
    return [];
  }
  const tags = (raw as Object[]).map(value => value && typeof value === 'object' ?
    ModelsSafe.str(value as JsonMap, ['name', 'tag']) : String(value ?? ''));
  return uniqueTags(tags.join(','));
}

export function uniqueTags(text: string): string[] {
  return Array.from(new Set<string>(text.split(/[,，]/).map(value => value.trim()).filter(value => !!value)));
}

function isMTeam(value: string): boolean {
  return value.toLowerCase().replace(/[^a-z0-9]/g, '') === 'mteam';
}

function linkId(raw: string): string {
  const text = raw.trim();
  if (/^\d+$/.test(text)) return text;
  if (/^magnet:/i.test(text)) return '';
  const query = /[?&](?:tid|id|torrent_id|torrentid|topicid)=([^&#]+)/i.exec(text);
  if (query) {
    try { return decodeURIComponent(query[1]).trim(); } catch { return ''; }
  }
  const part = text.split(/[?#]/)[0].split('/').reverse().find(v => /^\d+(?:\.torrent)?$/i.test(v));
  return part?.split('.')[0] ?? '';
}

function directLink(value: string): boolean {
  if (/^magnet:\?/i.test(value)) return !/\s/.test(value) && /[?&]xt=urn:bt(?:ih|mh):[^&#]+/i.test(value);
  if (!/^https?:\/\/[^\s/?#\\]+(?:[/?][^\s\\]*)?$/i.test(value)) return false;
  try { return !!url.URL.parseURL(value).hostname; } catch { return false; }
}

export class PushSource {
  key: string = '';
  title: string = '';
  input: string = '';
  site: string = '';
  tid: string = '';
  filePath: string = '';
  cookie: string = '';
  generate: boolean = false;
  mandatory: boolean = false;

  static result(item: SearchTorrent, sites: SiteInfo[]): PushSource {
    const source = new PushSource();
    const site = item.siteFor(sites);
    source.key = item.resourceKey;
    source.title = item.title || item.subtitle || '未命名资源';
    source.input = item.url.trim();
    source.cookie = item.cookie.trim();
    source.site = (site?.site || item.siteId).trim();
    source.tid = item.tid.trim() || linkId(item.detailUrl) || linkId(item.url);
    source.mandatory = [source.site, item.siteId, item.siteName, site?.nickname ?? '', site?.name ?? ''].some(isMTeam);
    source.generate = source.mandatory || (!!source.site && !!source.tid &&
      !/^magnet:/i.test(source.input) && !/[?&](?:passkey|sign|token|auth|authkey|downhash|downloadkey|key)=/i.test(source.input));
    return source;
  }

  static manual(text: string, site?: SiteInfo): PushSource[] {
    // 数字列表可用逗号或分号分隔。保留下载链接参数中的标点及签名。
    const values = text.trim().split(/[\s，；]+|[,;](?=https?:\/\/|magnet:\?)/i)
      .flatMap(v => /^[\d,;]+$/.test(v) ? v.split(/[,;]/) : [v]).filter(v => !!v);
    const rows: PushSource[] = [];
    const seen = new Set<string>();
    for (const value of values) {
      const source = new PushSource();
      source.input = value;
      source.title = '第 ' + (rows.length + 1) + ' 条';
      source.site = site?.site || (site?.id ? String(site.id) : '');
      source.tid = /^\d+$/.test(value) || directLink(value) ? linkId(value) : '';
      source.mandatory = isMTeam(source.site) || isMTeam(site?.nickname ?? '') || isMTeam(site?.name ?? '');
      source.generate = source.mandatory || (!!source.site && !/^magnet:/i.test(value));
      source.key = JSON.stringify([source.site, source.generate && source.tid ? source.tid : value]);
      if (!seen.has(source.key)) {
        seen.add(source.key);
        rows.push(source);
      }
    }
    return rows;
  }

  get bySite(): boolean { return this.mandatory || this.generate; }

  get problem(): string {
    if (this.bySite) {
      if (!this.site) return '请选择来源站点';
      if (!this.tid || /[\s|,/?#\\]/.test(this.tid)) return '缺少有效的站点种子编号';
      return '';
    }
    if (this.filePath) return '';
    if (!directLink(this.input)) return '请输入下载链接，或选择站点后填写种子编号';
    if (/^https?:\/\/[^/]+\/(?:[^?#]*\/)?details?(?:\.php)?(?:[/?#]|$)/i.test(this.input)) {
      return '详情链接需指定来源站点';
    }
    return '';
  }
}

export class TorrentPush {
  savePath: string = '';
  category: string = '';
  tags: string = '';
  rename: string = '';
  paused: boolean = false;
  skipChecking: boolean = false;
  autoManagement: boolean = false;
  sequential: boolean = false;

  payload(isQb: boolean, rows: PushSource[], allowRename: boolean = true): JsonMap {
    if (!rows.length) throw new Error('请选择资源');
    const first = rows[0];
    if (rows.some(row => row.problem || row.site !== first.site || row.bySite !== first.bySite)) {
      throw new Error('资源来源或链接无效');
    }
    const body: JsonMap = { 'is_paused': this.paused };
    if (first.filePath) {
      body['urls'] = [];
    } else if (first.bySite) {
      // 传站点和编号即可。携带旧签名地址可能让后端跳过重新生成链接。
      body['site_id'] = first.site;
      body['ids'] = rows.map(row => row.tid);
      if (rows.length === 1) body['tid'] = first.tid;
    } else {
      body['urls'] = rows.map(row => row.input);
    }
    if (first.cookie.trim()) body['cookie'] = first.cookie.trim();
    if (this.savePath.trim()) {
      body['save_path'] = this.savePath.trim();
    }
    if (this.category.trim()) {
      body['category'] = this.category.trim();
    }
    if (isQb && allowRename && rows.length === 1 && this.rename.trim()) {
      body['rename'] = this.rename.trim();
    }
    const tags = uniqueTags(this.tags);
    if (tags.length) {
      body['tags'] = tags;
    }
    if (isQb) {
      body['is_skip_checking'] = this.skipChecking;
      body['use_auto_torrent_management'] = this.autoManagement;
      body['is_sequential_download'] = this.sequential;
      body['content_layout'] = 'Original';
    }
    return body;
  }
}

export function pushGroups(rows: PushSource[]): PushSource[][] {
  if (!rows.length) throw new Error('请选择要推送的资源');
  const groups: Map<string, PushSource[]> = new Map();
  const seen: Set<string> = new Set();
  for (const row of rows) {
    if (row.problem) throw new Error(row.title + ' · ' + row.problem);
    if (seen.has(row.key)) continue;
    seen.add(row.key);
    const key = JSON.stringify([row.site, row.bySite]);
    const current = groups.get(key) ?? [];
    current.push(row);
    groups.set(key, current);
  }
  return Array.from(groups.values());
}

export function pushMessage(text: string): string {
  const value = typeof text === 'string' ? text : '';
  return redactLog(value.replace(/(?:https?:\/\/|magnet:\?)\S+/gi, '[链接]')).slice(0, 160);
}

function rejected(result: JsonMap): boolean {
  return !!result['error'] || !!result['background'] ||
    ['ok', 'success', 'succeed', 'pushed'].some(key => result[key] !== undefined && !ModelsSafe.bool(result, [key]));
}

export class PushReport {
  confirmed: string[] = [];
  issues: string[] = [];

  // 服务端回退到链接推送时 failed 仍可能含文件下载错误。以最终逐项状态为准。
  accept(rows: PushSource[], result: JsonMap): void {
    const unknown = '未确认，重试前请核对下载器';
    if (!result || typeof result !== 'object' || Array.isArray(result)) {
      this.issues.push(unknown);
      return;
    }
    const detail = ModelsSafe.str(result, ['error']) || ModelsSafe.str(result, ['message', 'msg']);
    if (rejected(result)) {
      this.issues.push((rows[0].site || rows[0].title) + ' · ' + (pushMessage(detail) || unknown));
      return;
    }
    const raw = result['items'];
    if (Array.isArray(raw) && raw.length) {
      const byValue = new Map<string, JsonMap>();
      const duplicates = new Set<string>();
      (raw as JsonMap[]).forEach(item => {
        if (!item || typeof item !== 'object') return;
        const value = rows[0].filePath ? ModelsSafe.str(item, ['file', 'name', 'item']) :
          rows[0].bySite ? ModelsSafe.str(item, ['torrent_id', 'torrentId']) || ModelsSafe.str(item, ['item']) :
          ModelsSafe.str(item, ['item']) || ModelsSafe.str(item, ['url']);
        if (!value) return;
        if (byValue.has(value)) duplicates.add(value);
        byValue.set(value, item);
      });
      rows.forEach(row => {
        const key = row.filePath ? row.title : row.bySite ? row.tid : row.input;
        const item = duplicates.has(key) ? undefined : byValue.get(key);
        const status = item ? ModelsSafe.str(item, ['status']).trim().toLowerCase() : '';
        const success = item && !rejected(item) &&
          (['推送成功', 'success', 'ok', 'succeeded'].includes(status) ||
            (!status && ModelsSafe.bool(item, ['success', 'succeed', 'ok', 'pushed'])));
        if (success) this.confirmed.push(row.key);
        else {
          const message = item ? ModelsSafe.str(item, ['error', 'message', 'msg']) || status : '';
          this.issues.push(row.title + ' · ' + (pushMessage(message) || unknown));
        }
      });
      return;
    }
    const failed = result['failed'];
    const hasFailure = Array.isArray(failed) ? failed.length > 0 : !!failed;
    const files = Number(result['files'] ?? 0);
    const urls = Number(result['urls'] ?? 0);
    const counted = result['files'] !== undefined || result['urls'] !== undefined;
    const complete = counted ? Number.isInteger(files) && files >= 0 && Number.isInteger(urls) && urls >= 0 &&
      files + urls === rows.length : result['pushed'] === rows.length ||
      (rows.length === 1 && ['ok', 'pushed', 'success', 'succeed'].some(key => result[key] === true));
    if (!hasFailure && complete && (typeof result['pushed'] !== 'number' || result['pushed'] === rows.length)) {
      this.confirmed.push(...rows.map(row => row.key));
      return;
    }
    this.issues.push((rows[0].site || rows[0].title) + ' · ' + (pushMessage(detail) || unknown));
  }
}
