import { ModelsSafe } from './Models';
import { API } from '../common/Api';
import { util, url } from '@kit.ArkTS';

type JsonMap = Record<string, Object>;

function record(value: Object | undefined): boolean {
  return !!value && typeof value === 'object' && !Array.isArray(value);
}

// Go 的 SuccessRaw 对 map[string]json.RawMessage 按切片遍历，节点可能是 UTF-8 数字数组。
function sourceRow(value: Object): JsonMap {
  let row = value;
  if (Array.isArray(value)) {
    const bytes = value as number[];
    if (!bytes.every(n => Number.isInteger(n) && n >= 0 && n <= 255)) throw new Error('订阅数据编码异常');
    row = util.TextDecoder.create('utf-8').decodeToString(new Uint8Array(bytes));
  }
  if (typeof row === 'string') row = JSON.parse(row) as Object;
  if (!record(row)) throw new Error('订阅源格式异常');
  return row as JsonMap;
}

function sourceUrl(value: string): string {
  const address = value.trim();
  const error = '请填写有效的 HTTP 或 HTTPS 订阅地址';
  if (!/^https?:\/\/[^\s/?#]+(?:[/?]\S*)?$/i.test(address)) throw new Error(error);
  try {
    if (!url.URL.parseURL(address).hostname) throw new Error(error);
  } catch {
    throw new Error(error);
  }
  return address;
}

export class QbArticle {
  id: string;
  title: string;
  date: string;
  read: boolean;
  source: string;
  description: string;
  constructor(row: JsonMap, path: string) {
    this.id = ModelsSafe.str(row, ['id', 'article_id']);
    this.title = ModelsSafe.str(row, ['title', 'name']) || '未命名文章';
    this.date = ModelsSafe.str(row, ['date', 'pubDate', 'pub_date']);
    this.read = ModelsSafe.bool(row, ['isRead', 'is_read', 'read']);
    this.source = path;
    // 仅显示文本，不加载订阅内容里的远程资源。
    this.description = ModelsSafe.str(row, ['description', 'summary']).replace(/<[^>]+>/g, ' ')
      .replace(/&nbsp;/g, ' ').replace(/&amp;/g, '&').trim();
  }
}

export class QbSource {
  name: string;
  path: string;
  folder: boolean;
  url: string;
  loading: boolean;
  error: boolean;
  articles: QbArticle[] = [];
  depth: number;
  constructor(name: string, parent: string, row: JsonMap, depth: number) {
    this.name = name;
    this.path = parent ? parent + '\\' + name : name;
    this.depth = depth;
    this.folder = typeof row['url'] !== 'string' && typeof row['uid'] !== 'string';
    this.url = ModelsSafe.str(row, ['url']);
    this.loading = ModelsSafe.bool(row, ['isLoading', 'is_loading']);
    this.error = ModelsSafe.bool(row, ['hasError', 'has_error']);
    const list = row['articles'];
    if (Array.isArray(list)) this.articles = (list as JsonMap[]).filter(item => record(item))
      .map(item => new QbArticle(item, this.path));
  }

  static tree(raw: JsonMap, parent: string = '', depth: number = 0): QbSource[] {
    if (!record(raw) || depth > 64) throw new Error('订阅树格式异常');
    const result: QbSource[] = [];
    for (const name of Object.keys(raw)) {
      const row = sourceRow(raw[name]);
      const source = new QbSource(name, parent, row, depth);
      result.push(source);
      if (source.folder) result.push(...QbSource.tree(row, source.path, depth + 1));
    }
    return result;
  }
}

export function qbArticles(nodes: QbSource[], path: string, query: string, unread: boolean): QbArticle[] {
  const result: QbArticle[] = [];
  const q = query.trim().toLowerCase();
  for (const node of nodes) {
    if (path && node.path !== path && !node.path.startsWith(path + '\\')) continue;
    for (const article of node.articles) {
      if ((!unread || !article.read) && (!q || article.title.toLowerCase().includes(q))) result.push(article);
    }
  }
  return result;
}

export function qbMatches(raw: Object): string[] {
  const values: string[] = [];
  const groups: JsonMap = Array.isArray(raw) ? { '': raw } : raw as JsonMap;
  if (!record(groups)) throw new Error('匹配结果格式异常');
  for (const feed of Object.keys(groups)) {
    const matches = groups[feed];
    if (!Array.isArray(matches)) continue;
    for (const item of matches as Object[]) {
      const title = typeof item === 'string' ? item : record(item) ? ModelsSafe.str(item as JsonMap, ['title', 'name']) : '';
      if (title) values.push((feed ? feed + ' · ' : '') + title);
    }
  }
  return values;
}

export class QbRule {
  original: JsonMap;
  name: string;
  enabled: boolean;
  include: string;
  exclude: string;
  episodes: string;
  regex: boolean;
  smart: boolean;
  priority: string;
  days: string;
  feeds: string[];

  constructor(name: string = '', raw: JsonMap = {}) {
    this.original = raw;
    this.name = name;
    this.enabled = ModelsSafe.bool(raw, ['enabled']);
    this.include = ModelsSafe.str(raw, ['mustContain', 'must_contain']);
    this.exclude = ModelsSafe.str(raw, ['mustNotContain', 'must_not_contain']);
    this.episodes = ModelsSafe.str(raw, ['episodeFilter', 'episode_filter']);
    this.regex = ModelsSafe.bool(raw, ['useRegex', 'use_regex']);
    this.smart = ModelsSafe.bool(raw, ['smartFilter', 'smart_filter']);
    this.priority = String(ModelsSafe.number(raw, ['priority']));
    this.days = String(ModelsSafe.number(raw, ['ignoreDays', 'ignore_days']));
    this.feeds = ModelsSafe.strList(raw, ['affectedFeeds', 'affected_feeds']);
  }

  static list(raw: JsonMap): QbRule[] {
    if (!record(raw)) throw new Error('规则格式异常');
    return Object.keys(raw).map(name => {
      if (!record(raw[name])) throw new Error('规则格式异常');
      return new QbRule(name, raw[name] as JsonMap);
    });
  }

  payload(): JsonMap {
    const name = ruleName(this.name);
    if (!/^-?\d+$/.test(this.priority) || !/^\d+$/.test(this.days) ||
      Math.abs(Number(this.priority)) > 2147483647 || Number(this.days) > 2147483647) throw new Error('请检查优先级与忽略天数');
    // 编辑只覆盖可见字段。保留 torrentParams、旧字段和服务端记录的匹配历史。
    const rule: JsonMap = {};
    const aliases = ['use_regex', 'must_contain', 'must_not_contain', 'episode_filter', 'smart_filter',
      'ignore_days', 'affected_feeds'];
    for (const key of Object.keys(this.original)) {
      if (!aliases.includes(key)) rule[key] = this.original[key];
    }
    rule['enabled'] = this.enabled;
    rule['priority'] = Number(this.priority);
    rule['useRegex'] = this.regex;
    rule['mustContain'] = this.include;
    rule['mustNotContain'] = this.exclude;
    rule['episodeFilter'] = this.episodes;
    rule['smartFilter'] = this.smart;
    rule['ignoreDays'] = Number(this.days);
    rule['affectedFeeds'] = this.feeds.slice();
    return { 'rule_name': name, 'rule': rule };
  }
}

export function ruleName(raw: string): string {
  const name = raw.trim();
  if (!name || name === '.' || name === '..' || /[\\/\r\n]/.test(name)) throw new Error('请填写有效的规则名称，不含斜线');
  return name;
}

export function qbPath(raw: string): string {
  const parts = raw.trim().replace(/\//g, '\\').split('\\').map(v => v.trim());
  if (parts.some(v => !v || v === '.' || v === '..' || /[\r\n]/.test(v))) throw new Error('请填写完整路径，用 / 分隔层级');
  return parts.join('\\');
}

export class QbRequest {
  method: string;
  path: string;
  body: JsonMap;
  constructor(id: string, method: string, endpoint: string, body: JsonMap, name: string = '') {
    if (!/^[1-9]\d*$/.test(id)) throw new Error('请选择下载器');
    this.method = method;
    this.path = API.QB_RSS + '/' + endpoint + '/' + id + (name ? '/' + encodeURIComponent(ruleName(name)) : '');
    this.body = body;
  }

  static source(id: string, action: string, path: string, value: string = ''): QbRequest {
    const body: JsonMap = { 'path': qbPath(path) };
    switch (action) {
      case 'folder': return new QbRequest(id, 'POST', 'folders', body);
      case 'feed':
      case 'url':
        body['url'] = sourceUrl(value);
        return new QbRequest(id, action === 'feed' ? 'POST' : 'PUT', 'feeds', body);
      case 'move':
        const dest = qbPath(value);
        const current = String(body['path']);
        if (dest === current || dest.startsWith(current + '\\')) throw new Error('请选择不同的目标路径');
        return new QbRequest(id, 'PUT', 'item/move', { 'item_path': current, 'dest_path': dest });
      case 'refresh': return new QbRequest(id, 'POST', 'item/refresh', body);
      case 'remove': return new QbRequest(id, 'DELETE', 'item', body);
      case 'read':
        if (!value.trim()) throw new Error('文章缺少编号');
        body['article_id'] = value;
        return new QbRequest(id, 'POST', 'item/read', body);
      default: throw new Error('不支持的订阅操作');
    }
  }

  check(raw: JsonMap): void {
    if (!record(raw) || (typeof this.body['enabled'] === 'boolean' ?
      raw['enabled'] !== this.body['enabled'] : raw['ok'] !== true)) throw new Error('服务端未确认变更，请刷新核对');
  }
}
