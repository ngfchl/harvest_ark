import { Torrent } from './Models';
import { TrackerSiteMatcher } from './TrackerSites';
import { canonicalTrackerHost } from './TrackerHost';

export const TORRENT_STATES: string[] = ['全部', '下载中', '做种中', '等待中', '已停止', '错误'];
export const TORRENT_SORTS: string[] = ['原始顺序', '名称', '添加时间', '大小', '进度', '下载速度', '上传速度', '分享率', '队列位置'];

// 与 Flutter 一致，无显式分类的种子可按保存路径的任一级筛选。
function categoryLevels(item: Torrent): string[] {
  if (item.category) return [item.category];
  const parts = item.downloadDir.replace(/\\/g, '/').split('/').map(part => part.trim()).filter(part => !!part);
  return parts.map((part, index) => parts.slice(0, index + 1).join('/'));
}

export class TorrentFilter {
  query: string = '';
  state: number = 0;
  category: string = '';
  label: string = '';
  tracker: string = '';
  sort: number = 0;
  descending: boolean = true;

  copy(): TorrentFilter {
    const result = new TorrentFilter();
    result.query = this.query;
    result.state = this.state;
    result.category = this.category;
    result.label = this.label;
    result.tracker = this.tracker;
    result.sort = this.sort;
    result.descending = this.descending;
    return result;
  }

  get advanced(): boolean {
    return !!(this.category || this.label || this.tracker || this.sort);
  }

  private accepts(item: Torrent): boolean {
    if (this.state === 0) return true;
    if (item.error) return this.state === 5;
    if (this.state === 1) return item.status === 4;
    if (this.state === 2) return item.status === 6;
    if (this.state === 3) return [1, 2, 3, 5].includes(item.status);
    return this.state === 4 && item.status === 0;
  }

  private compare(a: Torrent, b: Torrent): number {
    switch (this.sort) {
      case 1: return a.name.localeCompare(b.name);
      case 2: return a.addedAt - b.addedAt;
      case 3: return a.sizeWhenDone - b.sizeWhenDone;
      case 4: return a.percentDone - b.percentDone;
      case 5: return a.rateDownload - b.rateDownload;
      case 6: return a.rateUpload - b.rateUpload;
      case 7: return a.uploadRatio - b.uploadRatio;
      case 8: return a.queuePosition - b.queuePosition;
      default: return 0;
    }
  }

  apply(rows: Torrent[]): Torrent[] {
    const query = this.query.trim().toLowerCase();
    if (!this.state && !query && !this.advanced) return rows;
    const trackerValues = this.tracker.split('\n').map(canonicalTrackerHost).filter(value => !!value);
    const filtered = rows.filter(item => this.accepts(item) && (!query || item.name.toLowerCase().includes(query)) &&
      (!this.category || categoryLevels(item).includes(this.category)) && (!this.label || item.labels.includes(this.label)) &&
      (!trackerValues.length || trackerValues.some(value => item.trackerHosts.includes(value) ||
        canonicalTrackerHost(item.trackerHost) === value)));
    if (this.sort) {
      filtered.sort((a, b) => (this.descending ? -1 : 1) * this.compare(a, b) || a.identity.localeCompare(b.identity));
    }
    return filtered;
  }
}

export class TorrentChoices {
  categories: string[] = [];
  labels: string[] = [];
  trackers: string[] = [];
  trackerLabels: string[] = [];
  constructor(rows: Torrent[], siteLabel?: (host: string) => string) {
    const categories = new Set<string>();
    const labels = new Set<string>();
    const trackers = new Set<string>();
    for (const item of rows) {
      for (const category of categoryLevels(item)) categories.add(category);
      for (const host of item.trackerHosts) {
        const normalized = canonicalTrackerHost(host);
        if (normalized) trackers.add(normalized);
      }
      if (item.trackerHost) trackers.add(canonicalTrackerHost(item.trackerHost));
      for (const label of item.labels) if (label) labels.add(label);
    }
    this.categories = ['全部分类', ...Array.from(categories).sort()];
    this.labels = ['全部标签', ...Array.from(labels).sort()];
    const grouped = new Map<string, string[]>();
    const groupedLabels = new Map<string, string>();
    Array.from(trackers).filter(host => !!host).forEach(host => {
      const label = siteLabel ? siteLabel(host) : host;
      const key = label === host ? 'host:' + host : 'site:' + label;
      const current = grouped.get(key) ?? [];
      if (!current.includes(host)) current.push(host);
      grouped.set(key, current);
      groupedLabels.set(key, label);
    });
    const keys = Array.from(grouped.keys()).sort((a, b) =>
      (groupedLabels.get(a) ?? a).localeCompare(groupedLabels.get(b) ?? b));
    this.trackers = [''].concat(keys.map(key => (grouped.get(key) ?? []).sort().join('\n')));
    this.trackerLabels = ['全部 Tracker'].concat(keys.map(key => groupedLabels.get(key) ?? key));
  }
}

export class TorrentStats {
  download: number = 0;
  upload: number = 0;
  downloading: number = 0;
  seeding: number = 0;
  stopped: number = 0;
  errors: number = 0;

  constructor(rows: Torrent[]) {
    for (const item of rows) {
      this.download += Math.max(0, item.rateDownload);
      this.upload += Math.max(0, item.rateUpload);
      if (item.error) this.errors++;
      else if (item.status === 4) this.downloading++;
      else if (item.status === 6) this.seeding++;
      else if (item.status === 0) this.stopped++;
    }
  }
}

export function speedCurve(values: number[]): number[][] {
  const peak = Math.max(1, ...values);
  const points: number[][] = [];
  if (values.length < 2) return [[0, 18], [52, 18]];
  for (let i = 0; i < values.length; i++) {
    points.push([52 * i / (values.length - 1), 18 - 16 * values[i] / peak]);
  }
  return points;
}
