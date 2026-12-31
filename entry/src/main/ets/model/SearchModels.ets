import { ModelsSafe, SiteInfo } from './Models';

type JsonMap = Record<string, Object>;

export function searchRows(raw: Object | null | undefined): JsonMap[] {
  if (!raw || typeof raw !== 'object') return [];
  const wrapper = raw as JsonMap;
  const list = Array.isArray(raw) ? raw : wrapper['results'] ?? wrapper['data'] ?? wrapper['torrents'];
  return Array.isArray(list) ? (list as JsonMap[]).filter(item => !!item && typeof item === 'object') : [];
}

export class SearchSettings {
  maxCount: number = 5;
  sitesEnabled: boolean = true;
  sites: string[] = [];

  static fromJson(raw: JsonMap | null): SearchSettings {
    const settings = new SearchSettings();
    if (raw) {
      const count = Number(raw['maxCount'] ?? 5);
      settings.maxCount = Number.isInteger(count) && count >= 0 ? count : 5;
      settings.sitesEnabled = raw['sitesEnabled'] !== false;
      settings.sites = ModelsSafe.strList(raw, ['sites']);
    }
    return settings;
  }

  request(keyword: string): JsonMap {
    return { 'key': keyword.trim(), 'max_count': this.maxCount, 'sites': this.sitesEnabled ? this.sites : [] };
  }
}

export function parseResourceTime(value: string): number {
  const text = value.trim();
  if (!text) return 0;
  if (/^\d{10,13}$/.test(text)) {
    const stamp = Number(text);
    return text.length === 10 ? stamp * 1000 : stamp;
  }
  const normalized = text.replace(/\//g, '-').replace(' ', 'T');
  const parsed = Date.parse(normalized);
  if (!Number.isNaN(parsed)) return parsed;
  const match = /^(\d{4})-(\d{1,2})-(\d{1,2})(?:\s+(\d{1,2}):(\d{2})(?::(\d{2}))?)?/.exec(text);
  return match ? new Date(Number(match[1]), Number(match[2]) - 1, Number(match[3]), Number(match[4] ?? 0),
    Number(match[5] ?? 0), Number(match[6] ?? 0)).getTime() : 0;
}

export function resourceSeasons(title: string, subtitle: string = ''): string[] {
  const text = (title + ' ' + subtitle).toUpperCase();
  const result: string[] = [];
  const pattern = /(^|[^A-Z0-9])S(\d{1,2})(?=[^0-9]|$)/g;
  for (const match of text.matchAll(pattern)) {
    const number = Number(match[2]);
    if (Number.isInteger(number) && number >= 0 && number <= 99) {
      const label = 'S' + String(number).padStart(2, '0');
      if (!result.includes(label)) result.push(label);
    }
  }
  return result;
}

export function resourceEpisodes(title: string, subtitle: string = ''): string[] {
  const text = (title + ' ' + subtitle).toUpperCase();
  const result: string[] = [];
  const add = (number: number): void => {
    if (Number.isInteger(number) && number > 0 && number <= 999) {
      const label = 'E' + String(number).padStart(2, '0');
      if (!result.includes(label)) result.push(label);
    }
  };
  const ranges = /(^|[^A-Z0-9])(?:S\d{1,2})?E(?:P)?(\d{1,3})\s*[-~－–—]\s*(?:(?:S\d{1,2})?E(?:P)?)?(\d{1,3}|\*\*)(?=[^A-Z0-9]|$)/g;
  for (const match of text.matchAll(ranges)) {
    const start = Number(match[2]);
    const end = /^\d+$/.test(match[3]) ? Number(match[3]) : -1;
    if (start <= 0) continue;
    if (end < start || end - start > 80) add(start);
    else for (let number = start; number <= end; number++) add(number);
  }
  const singles = /(^|[^A-Z0-9])(?:S\d{1,2})?E(?:P)?(\d{1,3})(?=[^0-9]|$)/g;
  for (const match of text.matchAll(singles)) add(Number(match[2]));
  return result;
}

export function normalizedSale(value: string): string {
  return value.trim() || '无优惠';
}

export function booleanHR(value: Object | undefined): boolean {
  if (typeof value === 'boolean') return value;
  if (typeof value === 'number') return value !== 0;
  if (typeof value === 'string') return ['1', 'true', 'yes', 'hr', '是'].includes(value.trim().toLowerCase());
  return false;
}

export class SearchTorrent {
  siteId: string = '';
  siteName: string = '';
  tid: string = '';
  title: string = '';
  subtitle: string = '';
  category: string = '';
  size: number = 0;
  seeders: number = 0;
  leechers: number = 0;
  completers: number = 0;
  url: string = '';
  detailUrl: string = '';
  published: string = '';
  sale: string = '';
  saleExpire: string = '';
  poster: string = '';
  cookie: string = '';
  progress: number = 0;
  tags: string[] = [];
  hr: boolean = false;
  seasons: string[] = [];
  episodes: string[] = [];
  facets: string[] = [];

  static fromJson(raw: JsonMap, fallbackSite: string = ''): SearchTorrent {
    const item = new SearchTorrent();
    item.siteName = ModelsSafe.str(raw, ['site_name', 'siteName', 'site']);
    item.siteId = ModelsSafe.str(raw, ['site_id', 'siteId']) || fallbackSite || item.siteName;
    item.tid = ModelsSafe.str(raw, ['tid', 'torrent_id', 'torrentId', 'id']);
    item.title = ModelsSafe.str(raw, ['title', 'name']);
    item.subtitle = ModelsSafe.str(raw, ['subtitle']);
    item.category = ModelsSafe.str(raw, ['category']);
    item.size = ModelsSafe.number(raw, ['size']);
    item.seeders = ModelsSafe.number(raw, ['seeders', 'seed']);
    item.leechers = ModelsSafe.number(raw, ['leechers', 'leech']);
    item.completers = ModelsSafe.number(raw, ['completers', 'completed']);
    item.url = ModelsSafe.str(raw, ['magnet_url', 'magnetUrl']).trim() ||
      ModelsSafe.str(raw, ['download_url', 'downloadUrl']).trim();
    item.detailUrl = ModelsSafe.str(raw, ['detail_url', 'detailUrl']).trim();
    item.published = ModelsSafe.str(raw, ['published', 'published_at', 'publish_time', 'release_time', 'added']);
    item.sale = normalizedSale(ModelsSafe.str(raw, ['sale_status', 'saleStatus', 'sale', 'free']));
    item.saleExpire = ModelsSafe.str(raw, ['sale_expire', 'saleExpire', 'free_expire', 'free_end']);
    item.poster = ModelsSafe.str(raw, ['poster']);
    item.cookie = ModelsSafe.str(raw, ['cookie']);
    item.progress = ModelsSafe.number(raw, ['progress']);
    item.tags = ModelsSafe.strList(raw, ['tags']).filter(tag => !!tag);
    if (raw['is_hr'] !== undefined || raw['isHr'] !== undefined) {
      item.hr = booleanHR(raw['is_hr'] ?? raw['isHr']);
    } else if (raw['hr'] !== undefined) {
      item.hr = !booleanHR(raw['hr']);
    }
    item.seasons = resourceSeasons(item.title, item.subtitle);
    item.episodes = resourceEpisodes(item.title, item.subtitle);
    item.facets = item.buildFacets();
    return item;
  }

  get resourceKey(): string {
    return JSON.stringify([this.siteId, this.tid || this.url || this.detailUrl || this.title]);
  }

  siteFor(sites: SiteInfo[]): SiteInfo | undefined {
    return sites.find(site => this.siteId !== '' && (String(site.id) === this.siteId ||
      [site.site, site.nickname, site.name].some(value => !!value && value.trim() === this.siteId)));
  }

  private buildFacets(): string[] {
    const values: string[] = [`优惠:${this.sale}`];
    if (this.siteId) values.push(`站点:${this.siteId}`);
    if (this.category) values.push(`分类:${this.category}`);
    this.tags.forEach(tag => values.push(`标签:${tag}`));
    const text = `${this.title} ${this.subtitle}`.toUpperCase();
    for (const resolution of ['720P', '1080P', '2160P', '4K', '8K']) {
      if (text.includes(resolution)) values.push(`分辨率:${resolution}`);
    }
    this.seasons.forEach(value => values.push(`季:${value}`));
    this.episodes.forEach(value => values.push(`集:${value}`));
    return values;
  }
}

export class SearchEvent {
  message: string = '';
  failed: boolean = false;
  done: boolean = false;
  items: SearchTorrent[] = [];

  static parse(line: string): SearchEvent | null {
    const text = line.startsWith('data:') ? line.substring(5).trim() : line.trim();
    const event = new SearchEvent();
    if (text === '[DONE]') {
      event.done = true;
      return event;
    }
    if (!text.startsWith('{') && !text.startsWith('[')) return null;
    let raw: JsonMap;
    try {
      raw = JSON.parse(text) as JsonMap;
    } catch {
      return null;
    }
    event.message = ModelsSafe.str(raw, ['msg', 'message']);
    event.failed = Number(raw['code'] ?? 0) !== 0 || raw['succeed'] === false;
    if (event.failed) return event;
    const data = raw['data'] === undefined ? raw : raw['data'];
    event.done = data === false || data === null;
    const site = ModelsSafe.str(raw, ['site', 'site_id']);
    event.items = searchRows(data).map(row => SearchTorrent.fromJson(row, site));
    return event;
  }
}

export const FILTER_GROUPS: string[] = ['站点', '优惠', '分类', '分辨率', '标签', '季', '集'];
export const SORT_FIELDS: string[] = ['做种', '大小', '发布', '标题', '副标题'];

export class ResourceFilter {
  choices: string[] = [];
  seededOnly: boolean = false;
  excludeHR: boolean = false;
  minSize: string = '';
  maxSize: string = '';

  get count(): number {
    return this.choices.length + Number(this.seededOnly) + Number(this.excludeHR) + Number(!!(this.minSize || this.maxSize));
  }

  apply(items: SearchTorrent[], field: string, ascending: boolean): SearchTorrent[] {
    const groups = FILTER_GROUPS.map(group => this.choices.filter(choice => choice.startsWith(`${group}:`)))
      .filter(choices => choices.length > 0);
    const min = Number(this.minSize) * 1073741824;
    const max = this.maxSize ? Number(this.maxSize) * 1073741824 : Infinity;
    return items.filter(item => (!this.seededOnly || item.seeders > 0) && (!this.excludeHR || !item.hr) &&
      item.size >= min && item.size <= max && groups.every(group => group.some(value => item.facets.includes(value))))
      .sort((left, right) => compareResource(left, right, field, ascending));
  }
}

function textCompare(left: string, right: string, ascending: boolean): number {
  const first = left.trim().toLowerCase();
  const second = right.trim().toLowerCase();
  if (!first || !second) return !first && !second ? 0 : !first ? 1 : -1;
  const delta: number = first < second ? -1 : first > second ? 1 : 0;
  return ascending ? delta : -delta;
}

function numberCompare(left: number, right: number, ascending: boolean): number {
  if (left === 0 || right === 0) return left === 0 && right === 0 ? 0 : left === 0 ? 1 : -1;
  const delta: number = left - right;
  return ascending ? delta : -delta;
}

export function compareResource(left: SearchTorrent, right: SearchTorrent, field: string, ascending: boolean): number {
  let delta = 0;
  if (field === '大小') delta = numberCompare(left.size, right.size, ascending);
  else if (field === '做种') delta = numberCompare(left.seeders, right.seeders, ascending);
  else if (field === '发布') {
    const first = parseResourceTime(left.published);
    const second = parseResourceTime(right.published);
    if (!first || !second) delta = !first && !second ? 0 : !first ? 1 : -1;
    else delta = ascending ? first - second : second - first;
  } else delta = textCompare(field === '标题' ? left.title : left.subtitle,
    field === '标题' ? right.title : right.subtitle, ascending);
  if (delta) return delta;
  const firstTime = parseResourceTime(left.published);
  const secondTime = parseResourceTime(right.published);
  if (firstTime !== secondTime) {
    if (!firstTime || !secondTime) return !firstTime ? 1 : -1;
    return secondTime - firstTime;
  }
  return textCompare(left.title, right.title, true);
}

export function defaultSortAscending(field: string): boolean {
  return field === '标题' || field === '副标题';
}
