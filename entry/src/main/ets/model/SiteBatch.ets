import { SiteInfo } from './Models';

export const SITE_ACTIONS: string[] = ['刷新信息', '签到', '启用站点', '停用站点'];

export function canRunSiteAction(site: SiteInfo, action: number): boolean {
  if (site.id <= 0 || !Number.isSafeInteger(site.id)) return false;
  switch (action) {
    case 0: return site.available;
    case 1: return site.available && site.isSign && !site.signedToday;
    case 2: return !site.available;
    case 3: return site.available;
    default: return false;
  }
}

export function bySiteOrder(sites: SiteInfo[]): SiteInfo[] {
  return sites.slice().sort((a, b) => a.sortId - b.sortId || a.id - b.id);
}

export function moveSite(sites: SiteInfo[], from: number, to: number): SiteInfo[] {
  const moved = sites.slice();
  if (!Number.isInteger(from) || !Number.isInteger(to) || from < 0 || to < 0 || from >= sites.length || to >= sites.length) return moved;
  moved.splice(to, 0, moved.splice(from, 1)[0]);
  return moved;
}

export class SiteRank {
  site: SiteInfo;
  rank: number;

  constructor(site: SiteInfo, rank: number) {
    this.site = site;
    this.rank = rank;
  }
}

export function siteOrderChanged(before: SiteInfo[], after: SiteInfo[]): boolean {
  const index = new Map<number, number>();
  for (const site of before) index.set(site.id, site.sortId);
  return index.size !== before.length || index.size !== after.length ||
    after.some(site => !Number.isSafeInteger(site.id) || site.id <= 0 || index.get(site.id) !== site.sortId) ||
    new Set<number>(after.map(site => site.id)).size !== after.length;
}

/** 正常排序只交换原序号。遇到重复序号才按目标位置重新编号。 */
export function siteRanks(order: SiteInfo[]): SiteRank[] {
  const old = bySiteOrder(order);
  const duplicate = old.some((item, i) => !Number.isSafeInteger(item.sortId) ||
    (i > 0 && old[i - 1].sortId === item.sortId));
  return order.map((site, index) => new SiteRank(site, duplicate ? index + 1 : old[index].sortId));
}

export function mismatchedRanks(expected: SiteRank[], actual: SiteInfo[]): SiteRank[] {
  const index = new Map<number, number>();
  for (const site of actual) index.set(site.id, site.sortId);
  return expected.filter(row => index.get(row.site.id) !== row.rank);
}

export class BatchReport {
  total: number;
  done: number = 0;
  failed: number[] = [];
  errors: string[] = [];

  constructor(total: number) {
    this.total = total;
  }

  remaining(chosen: SiteInfo[]): number[] {
    return this.failed.concat(chosen.slice(this.done).map(s => s.id));
  }

  get summary(): string {
    return `已提交 ${this.done - this.failed.length} · 失败 ${this.failed.length} · 未执行 ${this.total - this.done}`;
  }
}

/** 分次更新，不并发触发多个站点抓取。每次发送前重新检查停止和会话状态。 */
export async function runSiteBatch(sites: SiteInfo[], send: (site: SiteInfo) => Promise<void>,
  active: () => boolean, changed: (count: number) => void): Promise<BatchReport> {
  const report = new BatchReport(sites.length);
  for (const site of sites) {
    if (!active()) break;
    try {
      await send(site);
    } catch (e) {
      report.failed.push(site.id);
      report.errors.push(e instanceof Error ? e.message : '操作失败');
    }
    report.done++;
    changed(report.done);
  }
  return report;
}
