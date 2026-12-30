import { SiteConfig } from './SiteConfig';
import { SiteInfo } from './Models';

export const AVAILABILITY: string[] = ['全部', '可用', '不可用'];
export const CONDITIONS: string[] = ['不限', '无签到记录', '有新消息', '有新公告', '有新通知', '无今日数据',
  '有上传增量', '有下载增量', '有传输增量', '未设置代理', '缺少 UID', '缺少用户名', '缺少邮箱', '缺少 Cookie',
  '缺少 Passkey', '缺少 Authkey', '无站点数据', '注册时间异常', '有邀请', '无做种', '有下载中', '分享率低于 1', '保号', '毕业'];
export const SORTS: string[] = ['更新时间', '站点名称', '昵称', '注册时间', '最后访问', '做种体积', '魔力', '积分',
  '上传量', '上传增量', '下载量', '下载增量', '发布数', '时魔', '邀请', '下载中', '做种数', '分享率', '自定义排序'];

function dateKey(date: Date): string {
  return `${date.getFullYear()}-${String(date.getMonth() + 1).padStart(2, '0')}-${String(date.getDate()).padStart(2, '0')}`;
}

function normalize(text: string): string {
  return text.trim().toLowerCase();
}

function strip(text: string): string {
  return text.replace(/[^a-zA-Z0-9\u4e00-\u9fff]/g, '');
}

function indexOf(value: Object, values: string[], fallback: number): number {
  const n = Number(value);
  return Number.isInteger(n) && n >= 0 && n < values.length ? n : fallback;
}

export class SiteFilter {
  availability: number = 1;
  condition: number = 0;
  sort: number = 0;
  ascending: boolean = true;
  tags: string[] = [];
  types: string[] = [];
  structures: string[] = [];
  username: string = '';
  email: string = '';

  static restore(data: Record<string, Object> | null): SiteFilter {
    const f = new SiteFilter();
    if (!data) return f;
    f.availability = indexOf(data['availability'], AVAILABILITY, 1);
    f.condition = indexOf(data['condition'], CONDITIONS, 0);
    f.sort = indexOf(data['sort'], SORTS, 0);
    f.ascending = typeof data['ascending'] === 'boolean' ? data['ascending'] as boolean : f.sort === 0 || f.sort === 18;
    return f;
  }

  preferences(): Record<string, Object> {
    return { 'availability': this.availability, 'condition': this.condition, 'sort': this.sort, 'ascending': this.ascending };
  }

  copy(): SiteFilter {
    const f = SiteFilter.restore(this.preferences());
    f.tags = this.tags.slice();
    f.types = this.types.slice();
    f.structures = this.structures.slice();
    f.username = this.username;
    f.email = this.email;
    return f;
  }

  active(): boolean {
    return this.availability !== 1 || this.condition !== 0 || this.sort !== 0 || !this.ascending ||
      !!(this.tags.length || this.types.length || this.structures.length || this.username || this.email);
  }

  private matches(site: SiteInfo, config: SiteConfig | undefined, day: string, up: number, down: number): boolean {
    const status = site.latestDailyStatus;
    switch (this.condition) {
      case 1: return site.isSign && (!site.signInfo || Object.keys(site.signInfo).length === 0);
      case 2: return site.mail > 0;
      case 3: return site.notice > 0;
      case 4: return site.mail > 0 || site.notice > 0;
      case 5: return !site.latestStatusUpdatedAt.startsWith(day);
      case 6: return up > 0;
      case 7: return down > 0;
      case 8: return up > 0 || down > 0;
      case 9: return !site.proxy;
      case 10: return !site.userId;
      case 11: return !site.username;
      case 12: return !site.email;
      case 13: return !site.cookie;
      case 14: return !site.passkey;
      case 15: return !site.authkey;
      case 16: return !status;
      case 17: return !site.timeJoin || site.timeJoin.startsWith('0001');
      case 18: return !!status && status.invitation > 0;
      case 19: return !status || status.seed <= 0;
      case 20: return !!status && status.leech > 0;
      case 21: return !!status && status.ratio < 1;
      case 22: return config?.milestone(site) === '保号';
      case 23: return config?.milestone(site) === '毕业';
      default: return true;
    }
  }

  private sortKey(s: SiteInfo, up: number, down: number): number | string {
    const status = s.latestDailyStatus;
    switch (this.sort) {
      case 1: return s.site;
      case 2: return s.nickname;
      case 3: return s.timeJoin;
      case 4: return s.latestActive;
      case 5: return status?.seedVolume ?? 0;
      case 6: return status?.myBonus ?? 0;
      case 7: return status?.myScore ?? 0;
      case 8: return status?.uploaded ?? 0;
      case 9: return up;
      case 10: return status?.downloaded ?? 0;
      case 11: return down;
      case 12: return status?.publish ?? 0;
      case 13: return status?.bonusHour ?? 0;
      case 14: return status?.invitation ?? 0;
      case 15: return status?.leech ?? 0;
      case 16: return status?.seed ?? 0;
      case 17: return status?.ratio ?? 0;
      case 18: return s.sortId;
      default: return s.latestStatusUpdatedAt;
    }
  }

  apply(sites: SiteInfo[], configs: Map<string, SiteConfig>, query: string, now: Date = new Date()): SiteInfo[] {
    const q = normalize(query);
    const simple = strip(q);
    const today = dateKey(now);
    const yesterday = dateKey(new Date(now.getFullYear(), now.getMonth(), now.getDate() - 1));
    const keys = new Map<SiteInfo, number | string>();
    const result = sites.filter(s => {
      if (this.availability !== 0 && s.available !== (this.availability === 1)) return false;
      const config = configs.get(s.site);
      if (this.types.length && !this.types.includes(config?.type ?? '')) return false;
      if (this.structures.length && !this.structures.includes(config?.structure ?? '')) return false;
      if (this.tags.length && !this.tags.some(tag => s.tags.includes(tag))) return false;
      if (this.username && normalize(s.username) !== normalize(this.username)) return false;
      if (this.email && normalize(s.email) !== normalize(this.email)) return false;
      if (q) {
        const values = [s.site, s.nickname, s.mirror, config?.name ?? '', config?.nickname ?? ''].concat(config?.urls ?? []);
        if (!values.some(v => normalize(v).includes(q) || (!!simple && strip(normalize(v)).includes(simple)))) return false;
      }
      const a = s.dailyStatus?.[today];
      const b = s.dailyStatus?.[yesterday];
      const up = a && b ? a.uploaded - b.uploaded : 0;
      const down = a && b ? a.downloaded - b.downloaded : 0;
      if (!this.matches(s, config, today, up, down)) return false;
      keys.set(s, this.sortKey(s, up, down));
      return true;
    });
    return result.sort((a, b) => {
      const notices = b.mail + b.notice - a.mail - a.notice;
      if (this.sort === 18) {
        const order = a.sortId - b.sortId || a.id - b.id;
        return this.ascending ? order : -order;
      }
      if (notices) return notices;
      const x = keys.get(a) ?? 0;
      const y = keys.get(b) ?? 0;
      const cmp: number = x === y ? 0 : x < y ? -1 : 1;
      return this.ascending ? cmp : -cmp;
    });
  }
}
