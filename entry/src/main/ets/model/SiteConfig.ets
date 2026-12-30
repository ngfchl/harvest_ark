import { url } from '@kit.ArkTS';
import { SiteLevel, levelMilestone } from './SiteProgress';
import { SiteInfo } from './Models';
import { resolveResourceDetail } from './ResourceLink';

type JsonMap = Record<string, Object>;

// WebSite.url 和 page_search 的单个字符串可能包含逗号，不能按标签方式拆分。
function strings(value?: Object): string[] {
  if (Array.isArray(value)) return (value as Object[]).filter(v => v !== null && v !== undefined).map(v => String(v));
  return value === null || value === undefined || value === '' ? [] : [String(value)];
}

function parseLevels(value?: Object): SiteLevel[] {
  const items: SiteLevel[] = [];
  if (!value || typeof value !== 'object') return items;
  if (Array.isArray(value)) {
    (value as JsonMap[]).forEach((row: JsonMap, index: number) => {
      if (!row || typeof row !== 'object' || Array.isArray(row)) return;
      const level = new SiteLevel(`Level${index + 1}`, row);
      level.key = level.displayName();
      items.push(level);
    });
  } else {
    const map = value as JsonMap;
    for (const key of Object.keys(map)) {
      const v = map[key];
      const row: JsonMap = v && typeof v === 'object' ? v as JsonMap : { 'level': v };
      items.push(new SiteLevel(key, row));
    }
  }
  return items;
}

export class BrowseTarget {
  label: string;
  address: string;
  constructor(label: string, address: string) {
    this.label = label;
    this.address = address;
  }
}

export function browserOrigin(value: string): string {
  if (!/^https?:\/\//i.test(value) || /[\\\x00-\x1f]/.test(value)) return '';
  try {
    const parsed = url.URL.parseURL(value);
    if (parsed.username || parsed.password || !parsed.hostname) return '';
    return parsed.protocol.toLowerCase() + '//' + parsed.host.toLowerCase();
  } catch {
    return '';
  }
}

function hostOf(value: string): string {
  try {
    return url.URL.parseURL(value.trim()).hostname.toLowerCase();
  } catch {
    return '';
  }
}

export class SiteConfig {
  name: string;
  nickname: string;
  urls: string[];
  logo: string = '';
  type: string;
  structure: string;
  levels: SiteLevel[];
  private pages: Record<string, string> = {};
  private search: string[];

  constructor(row: JsonMap) {
    this.name = strings(row['name']).join(',');
    this.nickname = strings(row['nickname']).join(',');
    this.urls = strings(row['url']);
    const logo = strings(row['logo'])[0]?.trim();
    if (logo) {
      try {
        const target = url.URL.parseURL(logo.startsWith('//') ? 'https:' + logo : logo, this.urls[0]);
        if (['https:', 'http:'].includes(target.protocol) && !target.username && !target.password) this.logo = target.href;
      } catch {
        // 图标地址格式有误时使用站点首字。
      }
    }
    this.type = strings(row['type']).join(',').trim();
    this.structure = strings(row['structure']).join(',').trim();
    this.levels = parseLevels(row['level']);
    this.search = strings(row['page_search']);
    for (const key of ['page_index', 'page_sign_in', 'page_torrents', 'page_user',
      'page_control_panel', 'page_message', 'page_mybonus', 'page_detail']) {
      this.pages[key] = strings(row[key]).find(s => !!s.trim())?.trim() ?? '';
    }
  }

  milestone(site: SiteInfo): string {
    return levelMilestone(this.levels, site.levelName);
  }

  // 名称与昵称比较先于镜像域名，保持 site_browser.dart 的匹配顺序。
  static forBrowser(site: SiteInfo, configs: SiteConfig[]): SiteConfig | undefined {
    const names = [site.site, site.nickname].map(s => s.trim().toLowerCase()).filter(s => !!s);
    const config = configs.find(c => names.includes(c.name.trim().toLowerCase()) ||
      names.includes(c.nickname.trim().toLowerCase()));
    if (config) return config;
    const host = hostOf(site.mirror);
    return host ? configs.find(c => c.urls.some(u => hostOf(u) === host)) : undefined;
  }

  detailAddress(site: SiteInfo, tid: string, existing: string = ''): string {
    const base = site.mirror.trim() || site.url.trim() || this.urls[0] || '';
    return resolveResourceDetail(existing, base, this.pages['page_detail'] ?? '', tid, this.urls);
  }

  targets(site: SiteInfo): BrowseTarget[] {
    const base = site.mirror.trim() || site.url.trim() || this.urls[0] || '';
    const origin = browserOrigin(base);
    const result: BrowseTarget[] = [];
    if (!origin) return result;
    const add = (label: string, raw: string, hideApi: boolean = false, userId: string = ''): void => {
      let path = raw.trim();
      if (!path || (hideApi && path.toLowerCase().includes('api/'))) return;
      if (path.includes('{}')) {
        if (!userId.trim()) return;
        path = path.split('{}').join(encodeURIComponent(userId.trim()));
      }
      try {
        let target = url.URL.parseURL(path, base);
        if (browserOrigin(target.href) !== origin) {
          if (!this.urls.some(address => browserOrigin(address) === browserOrigin(target.href) && !!browserOrigin(address))) return;
          // 模板常使用本站的主域名。仅复用路径，实际浏览始终留在当前镜像。
          target = url.URL.parseURL(origin + '/' + target.pathname.replace(/^\/+/, '') + target.search + target.hash);
        }
        if (!['http:', 'https:'].includes(target.protocol) || !target.hostname ||
          target.username || target.password) return;
        target.pathname = target.pathname.replace(/\/{2,}/g, '/');
        if (!result.some(item => item.label === label && item.address === target.href)) {
          result.push(new BrowseTarget(label, target.href));
        }
      } catch {
        // 配置中的无效链接不能阻止其他入口加载。
      }
    };
    add('首页', this.pages['page_index'] || base);
    if (!result.length) add('首页', base);
    add('签到页', this.pages['page_sign_in'], true);
    add('种子页', this.pages['page_torrents']);
    this.search.forEach((path: string, i: number) => add(i ? `搜索页 ${i + 1}` : '搜索页', path.split('{}').join('')));
    add('个人中心', this.pages['page_user'], true, site.userId);
    add('控制中心', this.pages['page_control_panel'], false, site.userId);
    add('消息中心', this.pages['page_message']);
    add('魔力页面', this.pages['page_mybonus']);
    return result;
  }
}
