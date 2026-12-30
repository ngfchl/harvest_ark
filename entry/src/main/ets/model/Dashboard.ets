import { parseNumeric } from './Models';

type JsonMap = Record<string, Object>;

function mapOf(value?: Object): JsonMap {
  return value && typeof value === 'object' && !Array.isArray(value) ? value as JsonMap : {};
}

function rows(value?: Object): JsonMap[] {
  if (!Array.isArray(value)) return [];
  return (value as JsonMap[]).filter(v => !!v && typeof v === 'object' && !Array.isArray(v));
}

function valueOf(row: JsonMap, key: string): Object {
  const snake = key.replace(/[A-Z]/g, (letter: string) => '_' + letter.toLowerCase());
  return row[key] ?? row[snake];
}

export function maskedName(name: string, privacy: boolean): string {
  if (!privacy || !name) return name;
  if (name.length === 1) return '*';
  return name[0] + '*' + (name.length > 2 ? name[name.length - 1] : '');
}

export class KvItem {
  name: string;
  value: number;

  constructor(row: JsonMap) {
    this.name = String(row['name'] ?? row['key'] ?? row['label'] ?? row['site'] ?? '');
    this.value = parseNumeric(row['value'] ?? row['count'] ?? row['total'] ?? row['size']);
  }
}

export class TransferRecord {
  date: string;
  uploaded: number;
  downloaded: number;
  published: number;

  constructor(row: JsonMap) {
    this.date = String(row['created_at'] ?? row['createdAt'] ?? '').trim();
    this.uploaded = parseNumeric(row['uploaded']);
    this.downloaded = parseNumeric(row['downloaded']);
    this.published = parseNumeric(row['published']);
  }
}

export class SiteStatus extends TransferRecord {
  name: string;
  constructor(row: JsonMap) {
    super(mapOf(row['value']));
    this.name = String(row['name'] ?? '');
  }
}

export class SiteSeries {
  name: string;
  records: TransferRecord[];
  constructor(row: JsonMap) {
    this.name = String(row['name'] ?? '');
    this.records = rows(row['value']).map(record => new TransferRecord(record));
  }
}

/** 对应 dashboard_data.dart 的 API 和缓存两种字段写法。 */
export class DashboardData {
  totals: Record<string, number> = {};
  emailCount: KvItem[];
  usernameCount: KvItem[];
  uploadIncrementDataList: KvItem[];
  downloadIncrementDataList: KvItem[];
  seedDataList: KvItem[];
  statusList: SiteStatus[];
  stackChartDataList: SiteSeries[];
  uploadMonthIncrementDataList: SiteSeries[];
  earliestSite: JsonMap;
  updatedAt: string;

  constructor(data: JsonMap) {
    for (const key of ['totalUploaded', 'totalDownloaded', 'totalSeedVol', 'totalSeeding', 'totalLeeching',
      'todayUploadIncrement', 'todayDownloadIncrement', 'totalPublished', 'siteCount']) {
      const value = valueOf(data, key);
      this.totals[key] = parseNumeric(key === 'totalSeedVol' ? value ?? data['total_seed_volume'] : value);
    }
    this.updatedAt = String(valueOf(data, 'updatedAt') ?? '');
    this.earliestSite = mapOf(valueOf(data, 'earliestSite'));
    this.emailCount = this.kv(data, 'emailCount');
    this.usernameCount = this.kv(data, 'usernameCount');
    this.uploadIncrementDataList = this.kv(data, 'uploadIncrementDataList');
    this.downloadIncrementDataList = this.kv(data, 'downloadIncrementDataList');
    this.seedDataList = this.kv(data, 'seedDataList');
    this.statusList = rows(valueOf(data, 'statusList')).map(row => new SiteStatus(row));
    this.stackChartDataList = rows(valueOf(data, 'stackChartDataList')).map(row => new SiteSeries(row));
    this.uploadMonthIncrementDataList = rows(valueOf(data, 'uploadMonthIncrementDataList')).map(row => new SiteSeries(row));
  }

  private kv(data: JsonMap, key: string): KvItem[] {
    return rows(valueOf(data, key)).map(row => new KvItem(row));
  }

  static top(values: KvItem[]): KvItem[] {
    return values.filter(v => !!v.name && v.value > 0).sort((a, b) => b.value - a.value);
  }

  details(date: string, monthly: boolean): SiteStatus[] {
    const items: SiteStatus[] = [];
    for (const site of monthly ? this.uploadMonthIncrementDataList : this.stackChartDataList) {
      const item = new SiteStatus({ 'name': site.name });
      for (const row of site.records) {
        if ((monthly ? row.date.slice(0, 7) : row.date) !== date) continue;
        item.uploaded += row.uploaded;
        item.downloaded += row.downloaded;
        item.published += row.published;
      }
      if (item.uploaded || item.downloaded || item.published) items.push(item);
    }
    return items.sort((a, b) => b.uploaded - a.uploaded || b.downloaded - a.downloaded || b.published - a.published);
  }

  // phone_dashboard_view.dart 按所有站点的日期并集取最近 N 天，按日期求和。
  // 月度数据按 YYYY-MM 归并，避免服务端返回时间戳时同一个月出现多行。
  trend(days: number, monthly: boolean = false): TransferRecord[] {
    const totals = new Map<string, TransferRecord>();
    const series = monthly ? this.uploadMonthIncrementDataList : this.stackChartDataList;
    for (const site of series) {
      for (const row of site.records) {
        if (!row.date) continue;
        const date = monthly ? row.date.slice(0, 7) : row.date;
        if (!date) continue;
        const point = totals.get(date) ?? new TransferRecord({});
        point.date = date;
        point.uploaded += row.uploaded;
        point.downloaded += row.downloaded;
        point.published += row.published;
        totals.set(date, point);
      }
    }
    return Array.from(totals.keys()).sort().slice(-days).map(key => totals.get(key)!);
  }
}

export class ServerStatus {
  cpu: number = 0;
  cores: number = 0;
  memory: number = 0;
  limit: number = 0;
  percent: number = 0;
  upload: number = 0;
  download: number = 0;
  timestamp: string = '';
  docker: boolean = false;

  static parse(text: string): ServerStatus | null {
    try {
      const row = JSON.parse(text) as JsonMap;
      if (row['code'] !== 0) return null;
      const data = mapOf(row['data']);
      if (data['type'] === 'connected' || !(data['cpu'] || data['memory'] || data['network'])) return null;
      const result = new ServerStatus();
      const cpu = mapOf(data['cpu']);
      const memory = mapOf(data['memory']);
      const network = mapOf(data['network']);
      result.cpu = parseNumeric(cpu['percent']);
      result.cores = parseNumeric(cpu['limitCores']);
      result.percent = parseNumeric(memory['percent']);
      result.memory = parseNumeric(memory['usage']);
      result.limit = parseNumeric(memory['limit']);
      result.upload = parseNumeric(network['uploadSpeed']);
      result.download = parseNumeric(network['downloadSpeed']);
      result.timestamp = String(data['timestamp'] ?? '');
      result.docker = data['isDocker'] === true;
      return result;
    } catch {
      return null;
    }
  }
}

/** 发种按条数单独缩放，流量共用字节刻度。 */
export class TrendScale {
  bytes: number = 0;
  count: number = 0;

  constructor(points: TransferRecord[], metrics: string[]) {
    for (const point of points) {
      if (metrics.includes('upload')) this.bytes = Math.max(this.bytes, point.uploaded);
      if (metrics.includes('download')) this.bytes = Math.max(this.bytes, point.downloaded);
      if (metrics.includes('published')) this.count = Math.max(this.count, point.published);
    }
  }

  height(value: number, published: boolean = false): number {
    const max = published ? this.count : this.bytes;
    if (value <= 0 || max <= 0 || !Number.isFinite(value)) return 0;
    return Math.min(96, Math.max(2, value / max * 96));
  }
}

export class VolumeTile {
  name: string;
  uploaded: number;
  downloaded: number;
  remaining: number;
  action: string;

  constructor(name: string, uploaded: number, downloaded: number, remaining: number = 0, action: string = 'site') {
    this.name = name;
    this.uploaded = uploaded;
    this.downloaded = downloaded;
    this.remaining = remaining;
    this.action = action;
  }

  static fromSites(sites: SiteStatus[], limit: number, privacy: boolean): VolumeTile[] {
    const tiles = sites.slice(0, limit).map(site =>
      new VolumeTile(maskedName(site.name, privacy), site.uploaded, site.downloaded));
    if (sites.length > limit) {
      const other = new VolumeTile(`其他 ${sites.length - limit} 站`, 0, 0, sites.length - limit);
      for (let i = limit; i < sites.length; i++) {
        other.uploaded += sites[i].uploaded;
        other.downloaded += sites[i].downloaded;
      }
      tiles.push(other);
    }
    return tiles;
  }
}
