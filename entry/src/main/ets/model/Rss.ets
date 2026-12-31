import { ModelsSafe } from './Models';
import { redactLog } from './Redaction';

type JsonMap = Record<string, Object>;

export enum RssKind {
  Subscription, Feed, Tag, Plan, History
}

export const RSS_LABELS: string[] = ['订阅', 'RSS 源', '订阅标签', '订阅方案', '订阅历史'];
export const RSS_PATHS: string[] = ['subscriptions', 'feeds', 'tags', 'plans', 'history'];
export const TAG_LABELS: Record<string, string> = {
  'resolution': '分辨率', 'video_quality': '画质', 'video_codec': '视频编码', 'audio_codec': '音频编码',
  'source': '来源媒介', 'publisher': '制作组', 'season': '季数', 'publish_year': '发布年份', 'category': '分类',
  'discount': '优惠', 'tags': '其他标签', 'excludes': '排除词'
};
export const PLAN_FILTERS: string[] = ['resolution', 'video_codec', 'audio_codec', 'source', 'publisher',
  'discount', 'tags', 'excludes'];

export function rssValue(row: JsonMap, keys: string[]): Object | undefined {
  for (const key of keys) {
    if (row[key] !== undefined && row[key] !== null) return row[key];
  }
  return undefined;
}

export function rssValues(raw?: Object): string[] {
  if (raw === undefined || raw === null) return [];
  const text = String(raw).trim();
  if (typeof raw === 'string' && text.startsWith('[')) {
    try {
      const decoded = JSON.parse(text) as Object;
      if (Array.isArray(decoded)) return rssValues(decoded);
    } catch {
      return [];
    }
  }
  const parts = Array.isArray(raw) ? raw as Object[] : text.split(/[,，\n]/);
  return Array.from(new Set<string>(parts.map(item => String(item ?? '').trim()).filter(item => !!item)));
}

export function rssEditText(raw?: Object): string {
  const terms = rssValues(raw);
  // 含逗号的单个条件不能在下次保存时拆成多项。
  return terms.some(term => /[,，\n]/.test(term) || term.startsWith('[')) ? JSON.stringify(terms) : terms.join(', ');
}

function camelKey(key: string): string {
  return key.replace(/_[a-z]/g, (part: string) => part[1].toUpperCase());
}

function rssRows(raw: Object, allowSingle: boolean, depth: number = 0): JsonMap[] {
  if (!raw) return [];
  if (Array.isArray(raw)) {
    return (raw as JsonMap[]).filter(row => !!row && typeof row === 'object' && !Array.isArray(row));
  }
  if (typeof raw === 'object' && depth < 4) {
    const row = raw as JsonMap;
    if (!Object.keys(row).length) return [];
    for (const key of ['items', 'results', 'rows', 'list', 'records', 'data']) {
      if (row[key] !== undefined) return rssRows(row[key], allowSingle, depth + 1);
    }
    if (allowSingle) return [row];
  }
  throw new Error('订阅列表格式异常');
}

export const RSS_STATES: string[] = ['全部', '已推送', '未推送', '失败', '已跳过'];

export class RssOutcome {
  pushed: boolean = false;
  failed: boolean = false;
  skipped: boolean = false;
  message: string = '';

  get state(): number {
    return this.failed ? 3 : this.skipped ? 4 : this.pushed ? 1 : 2;
  }

  get statusLabel(): string { return RSS_STATES[this.state]; }

  protected readStatus(row: JsonMap): void {
    const status = ModelsSafe.str(row, ['status', 'state']).trim().toLowerCase();
    const error = row['error'] ? String(row['error']).trim() : '';
    const text = error || ModelsSafe.str(row, ['message']) || ModelsSafe.str(row, ['summary', 'reason']);
    const title = String(row['title'] ?? '');
    const detail = title && text.startsWith(title) ? text.substring(title.length) : text;
    this.message = redactLog(text);
    this.pushed = ModelsSafe.bool(row, ['pushed', 'is_pushed', 'isPushed']) || ['pushed', '已推送'].includes(status);
    this.skipped = ModelsSafe.bool(row, ['skipped']) || ['skipped', 'skip', '已跳过'].includes(status) ||
      /跳过|已推送过|已禁用|重复推送|\bskipped\b/i.test(detail);
    this.failed = ModelsSafe.bool(row, ['failed']) || ['failed', 'error', '失败'].includes(status) ||
      (rssValue(row, ['success']) !== undefined && !ModelsSafe.bool(row, ['success'])) || !!error ||
      /失败|错误|不可用|未配置|正在执行中|不存在|超时|断线|拒绝|连接异常|timeout|timed out|refused|error|failed|offline/i.test(detail);
  }
}

const RSS_KNOWN_FIELDS: string[] = [
  'id', 'name', 'enabled', 'available', 'rss', 'url', 'sort', 'priority', 'site_id', 'category',
  'start_download', 'start', 'min_size_mb', 'max_size_mb', 'min_size', 'max_size', 'downloader_id',
  'downloader_category', 'downloader_save_path', 'rss_feed_ids', 'rss_list', 'keyword', 'excludes', 'exclude',
  'season', 'publish_year', 'douban_id', 'douban', 'imdb_id', 'imdb', 'tmdb_id', 'tmdb', 'plan_id',
  'feed_name', 'subscription_name', 'title', 'message', 'summary', 'pushed', 'published_at', 'created_at',
  'size', 'link', 'subscription_id', 'feed_id', 'torrent_url', 'updated_at', 'magnet', 'is_pushed',
  'skipped', 'failed', 'success', 'error'
].concat(PLAN_FILTERS);
const KNOWN_KEYS: Set<string> = new Set(RSS_KNOWN_FIELDS.concat(RSS_KNOWN_FIELDS.map(camelKey)));

export class RssEntry extends RssOutcome {
  id: number = 0;
  name: string = '';
  enabled: boolean = true;
  url: string = '';
  sort: string = '1';
  siteId: number = 0;
  category: string = '';
  start: boolean = true;
  minSize: string = '1024';
  maxSize: string = '20480';
  filters: Record<string, string> = {};
  downloaderId: number = 0;
  downloadCategory: string = '';
  savePath: string = '';
  feedIds: number[] = [];
  keyword: string = '';
  excludes: string = '';
  season: string = '';
  years: string = '';
  douban: string = '';
  imdb: string = '';
  tmdb: string = '';
  planId: number = 0;
  feedId: number = 0;
  subscriptionId: number = 0;
  feedName: string = '';
  subscriptionName: string = '';
  title: string = '';
  time: string = '';
  size: number = 0;
  link: string = '';
  torrentUrl: string = '';
  extra: JsonMap = {};

  static parse(row: JsonMap): RssEntry {
    const item = new RssEntry();
    item.id = ModelsSafe.number(row, ['id']);
    item.name = String(row['name'] ?? '');
    item.enabled = ModelsSafe.bool({ 'state': rssValue(row, ['enabled', 'available']) ?? true }, ['state']);
    item.url = ModelsSafe.str(row, ['rss', 'url']);
    item.sort = String(rssValue(row, ['sort', 'priority']) ?? 1);
    item.siteId = ModelsSafe.number(row, ['site_id', 'siteId']);
    item.category = String(row['category'] ?? '');
    item.start = ModelsSafe.bool({ 'start': rssValue(row, ['start_download', 'startDownload', 'start']) ?? true }, ['start']);
    const minSize = rssValue(row, ['min_size_mb', 'minSizeMb']);
    const maxSize = rssValue(row, ['max_size_mb', 'maxSizeMb']);
    item.minSize = String(minSize ?? Number(rssValue(row, ['min_size', 'minSize']) ?? 1) * 1024);
    item.maxSize = String(maxSize ?? Number(rssValue(row, ['max_size', 'maxSize']) ?? 20) * 1024);
    for (const key of PLAN_FILTERS) {
      const aliases = key === 'excludes' ? [key, 'exclude'] : [key, camelKey(key)];
      item.filters[key] = rssEditText(rssValue(row, aliases));
    }
    item.downloaderId = ModelsSafe.number(row, ['downloader_id', 'downloaderId']);
    item.downloadCategory = String(rssValue(row, ['downloader_category', 'downloaderCategory']) ?? '');
    item.savePath = String(rssValue(row, ['downloader_save_path', 'downloaderSavePath']) ?? '');
    item.feedIds = rssValues(rssValue(row, ['rss_feed_ids', 'rssFeedIds', 'rss_list', 'rssList'])).map(value => Number(value))
      .filter(value => Number.isInteger(value) && value > 0);
    item.keyword = String(row['keyword'] ?? '');
    item.excludes = rssEditText(rssValue(row, ['excludes', 'exclude']));
    item.season = String(row['season'] ?? '');
    item.years = rssEditText(rssValue(row, ['publish_year', 'publishYear']));
    item.douban = ModelsSafe.str(row, ['douban_id', 'doubanId', 'douban']);
    item.imdb = ModelsSafe.str(row, ['imdb_id', 'imdbId', 'imdb']);
    item.tmdb = ModelsSafe.str(row, ['tmdb_id', 'tmdbId', 'tmdb']);
    item.planId = ModelsSafe.number(row, ['plan_id', 'planId']);
    item.feedId = ModelsSafe.number(row, ['feed_id', 'feedId']);
    item.subscriptionId = ModelsSafe.number(row, ['subscription_id', 'subscriptionId']);
    item.feedName = String(rssValue(row, ['feed_name', 'feedName']) ?? '');
    item.subscriptionName = String(rssValue(row, ['subscription_name', 'subscriptionName']) ?? '');
    item.title = String(row['title'] ?? '');
    item.readStatus(row);
    item.time = ModelsSafe.str(row, ['published_at', 'publishedAt']) || ModelsSafe.str(row, ['created_at', 'createdAt']) ||
      ModelsSafe.str(row, ['updated_at', 'updatedAt', 'time', 'date']);
    item.size = ModelsSafe.number(row, ['size']);
    item.link = String(row['link'] ?? '');
    item.torrentUrl = ModelsSafe.str(row, ['torrent_url', 'torrentUrl', 'magnet']);
    for (const key of Object.keys(row)) {
      if (!KNOWN_KEYS.has(key)) item.extra[key] = row[key];
    }
    return item;
  }

  static list(raw: Object): RssEntry[] {
    return rssRows(raw, false).map(RssEntry.parse);
  }

  validate(kind: RssKind): string {
    if (!this.name.trim()) return '请填写名称';
    if (kind === RssKind.Feed) {
      if (!/^https?:\/\/[^\s/?#]+[^\s]*$/i.test(this.url.trim())) return '请输入有效的 HTTP 或 HTTPS 地址';
      if (!/^\d+$/.test(this.sort) || !Number.isSafeInteger(Number(this.sort))) return '排序应为非负整数';
    }
    if (kind === RssKind.Plan) {
      if (!this.downloaderId) return '请先选择下载器';
      if (![this.minSize, this.maxSize].every(value => /^\d+$/.test(value) && Number.isSafeInteger(Number(value)))) {
        return '大小应为非负整数';
      }
      if (Number(this.maxSize) > 0 && Number(this.minSize) > Number(this.maxSize)) return '最小值不能超过最大值';
    }
    if (kind === RssKind.Subscription && !this.planId) return '请先选择订阅方案';
    return '';
  }

  payload(kind: RssKind): JsonMap {
    const body: JsonMap = {};
    for (const key of Object.keys(this.extra)) body[key] = this.extra[key];
    body['name'] = this.name.trim();
    if (kind === RssKind.Feed) {
      body['rss'] = this.url.trim();
      body['sort'] = Number(this.sort);
      body['available'] = this.enabled;
      body['site_id'] = this.siteId;
      return body;
    }
    body['enabled'] = this.enabled;
    if (kind === RssKind.Tag || kind === RssKind.Plan) body['category'] = this.category.trim();
    if (kind === RssKind.Plan) {
      body['start_download'] = this.start;
      body['min_size_mb'] = Number(this.minSize);
      body['max_size_mb'] = Number(this.maxSize);
      body['downloader_id'] = this.downloaderId;
      body['downloader_category'] = this.downloadCategory.trim();
      body['downloader_save_path'] = this.savePath.trim();
      body['rss_feed_ids'] = this.feedIds.slice();
      for (const key of PLAN_FILTERS) body[key] = rssValues(this.filters[key]);
    } else if (kind === RssKind.Subscription) {
      body['keyword'] = this.keyword.trim();
      body['excludes'] = rssValues(this.excludes);
      body['season'] = this.season.trim();
      body['publish_year'] = rssValues(this.years);
      body['douban_id'] = this.douban.trim();
      body['imdb_id'] = this.imdb.trim();
      body['tmdb_id'] = this.tmdb.trim();
      body['plan_id'] = this.planId;
    }
    return body;
  }

  copy(kind: RssKind): RssEntry {
    const item = RssEntry.parse(this.payload(kind));
    item.id = this.id;
    return item;
  }
}

export class RssRunResult extends RssOutcome {
  subscriptionId: number = 0;
  name: string = '';
  title: string = '';
  torrentUrl: string = '';

  static parse(row: JsonMap): RssRunResult {
    const item = new RssRunResult();
    item.subscriptionId = ModelsSafe.number(row, ['subscription_id', 'subscriptionId']);
    item.name = ModelsSafe.str(row, ['name', 'subscription_name', 'subscriptionName']);
    item.title = String(row['title'] ?? '');
    item.torrentUrl = ModelsSafe.str(row, ['torrent_url', 'torrentUrl', 'magnet']);
    item.readStatus(row);
    // RunAll 可能只提供 pushErr.Error()，没有 failed 字段。无匹配和停用有单独的提示。
    if (!item.pushed && !item.skipped && item.message &&
      !/无匹配|没有获取到匹配|未匹配|没有匹配|暂无|未推送|no match|pending/i.test(item.message)) item.failed = true;
    return item;
  }

  static list(raw: Object): RssRunResult[] {
    return rssRows(raw, true).map(RssRunResult.parse);
  }
}

export class RssRunSummary {
  total: number = 0;
  pushed: number = 0;
  failed: number = 0;
  skipped: number = 0;
  pending: number = 0;

  constructor(results: RssRunResult[]) {
    this.total = results.length;
    for (const result of results) {
      if (result.failed) this.failed++;
      else if (result.skipped) this.skipped++;
      else if (result.pushed) this.pushed++;
      else this.pending++;
    }
  }
}
