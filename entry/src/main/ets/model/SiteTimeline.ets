import { SiteInfo } from './Models';

export const TIMELINE_FIELDS: string[] = ['注册时长', '上传量', '下载量', '邀请数', '用户名', '邮箱', 'UID'];
export const TIMELINE_OWNERS: string[] = ['全部站点', '已拥有', '未拥有'];
export const TIMELINE_INVITES: string[] = ['全部邀请', '有邀请', '无邀请'];

export function registrationTime(value: string): number {
  const text = value.trim();
  if (!text || text.startsWith('0001-') || text.startsWith('0000-')) return 0;
  const ts = Date.parse(text.replace(' ', 'T'));
  return Number.isFinite(ts) && ts > 0 && ts <= Date.now() ? ts : 0;
}

export class TimelineRow {
  site?: SiteInfo;
  name: string;
  title: string;
  urls: string[];
  group: number;
  invites: number;
  registered: number;

  constructor(name: string, nickname: string, urls: string[], site?: SiteInfo) {
    this.site = site;
    this.name = name;
    this.title = site?.nickname.trim() || nickname || name;
    this.group = !site ? 2 : site.available ? 0 : 1;
    this.invites = site?.latestDailyStatus?.invitation ?? 0;
    this.urls = Array.from(new Set<string>([site?.mirror ?? '', ...urls].map(s => s.trim())
      .filter(s => /^https?:\/\/[^\s/@]+(?:\/[^\s]*)?$/i.test(s))));
    this.registered = registrationTime(site?.timeJoin ?? '');
  }

  duration(): string {
    if (!this.registered) return '未登记';
    const days = Math.floor((Date.now() - this.registered) / 86400000);
    return days < 365 ? `${days} 天` : `${Math.floor(days / 365)} 年 ${days % 365} 天`;
  }

  date(): string {
    if (!this.registered) return '未登记';
    const d = new Date(this.registered);
    return [d.getFullYear(), String(d.getMonth() + 1).padStart(2, '0'), String(d.getDate()).padStart(2, '0')].join('-');
  }

  static filter(rows: TimelineRow[], owner: number, invite: number, byInvite: boolean, asc: boolean,
    query: string): TimelineRow[] {
    const word = query.trim().toLowerCase();
    return rows.filter(row => {
      if ((owner === 1 && !row.site) || (owner === 2 && !!row.site)) return false;
      if ((invite === 1 && row.invites <= 0) || (invite === 2 && row.invites > 0)) return false;
      return !word || [row.name, row.title, row.site?.username, row.site?.email, row.site?.userId]
        .join(' ').toLowerCase().includes(word);
    }).sort((a, b) => {
      if (a.group !== b.group) return a.group - b.group;
      if (a.site && b.site) {
        if (!byInvite && !!a.registered !== !!b.registered) return a.registered ? -1 : 1;
        const delta = byInvite ? a.invites - b.invites : a.registered - b.registered;
        if (delta) return asc ? delta : -delta;
      }
      return a.title.localeCompare(b.title);
    });
  }
}
