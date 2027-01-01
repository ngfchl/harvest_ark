import { registrationTime } from './SiteTimeline';
import { KvItem, DashboardData } from './Dashboard';
import { ModelsSafe } from './Models';

type JsonMap = Record<string, Object>;

export const CARDS: Record<string, string> = {
  'overview': '数据总览', 'designation': '称号进度', 'server': '服务器状态', 'trend': '传输趋势',
  'month': '月度增量', 'published': '月度发种', 'treemap': '站点体积分布', 'upload': '上传增量分布',
  'download': '下载增量分布', 'seed': '做种分布', 'email': '邮箱分布', 'username': '用户名分布', 'uid': 'UID 分布'
};

/** 总览卡片中的可选指标，key 作为持久化格式的一部分。 */
export const OVERVIEW_METRICS: Record<string, string> = {
  'totalUploaded': '上传总量',
  'totalDownloaded': '下载总量',
  'totalSeeding': '做种数量',
  'totalSeedVol': '做种体积',
  'totalLeeching': '下载中',
  'totalPublished': '发种数',
  'todayUploadIncrement': '今日上传',
  'todayDownloadIncrement': '今日下载',
  'pAge': 'P 龄'
};

/** 趋势图中的可选指标。 */
export const CHART_METRICS: Record<string, string> = {
  'upload': '上传',
  'download': '下载',
  'published': '发种'
};

function normalizedList(raw: Object | undefined, allowed: Record<string, string>, fallback: string[]): string[] {
  if (!Array.isArray(raw)) return fallback.slice();
  const values = (raw as Array<Object>).map(item => String(item)).filter(item => !!allowed[item]);
  const result = Array.from(new Set<string>(values));
  return result.length ? result : fallback.slice();
}

export class DashboardLayout {
  order: string[] = Object.keys(CARDS);
  hidden: string[] = ['uid'];
  count: number = 15;
  metrics: string[] = Object.keys(OVERVIEW_METRICS);
  chartMetrics: string[] = Object.keys(CHART_METRICS);
  trendDays: number = 7;

  constructor(raw: JsonMap | null = null) {
    if (!raw) return;
    const saved = ModelsSafe.strList(raw, ['order']).filter(k => this.order.includes(k));
    this.order = Array.from(new Set<string>(saved.concat(this.order)));
    if (Array.isArray(raw['hidden'])) {
      this.hidden = ModelsSafe.strList(raw, ['hidden']).filter(key => this.order.includes(key));
    }
    if (Array.isArray(raw['metrics'])) {
      const saved = (raw['metrics'] as Array<Object>).map(item => String(item));
      const migrated = saved.flatMap(key => key === 'activity' ? ['totalLeeching', 'totalPublished'] : [key]);
      this.metrics = normalizedList(migrated, OVERVIEW_METRICS, Object.keys(OVERVIEW_METRICS));
    }
    this.chartMetrics = normalizedList(raw['chartMetrics'] ?? raw['chart_metrics'], CHART_METRICS,
      Object.keys(CHART_METRICS));
    const count = Number(raw['count']);
    if (Number.isInteger(count) && count >= 10 && count <= 50) this.count = count;
    const days = Number(raw['trendDays'] ?? raw['trend_days']);
    if ([1, 7, 30].includes(days)) this.trendDays = days;
  }

  visible(): string[] {
    return this.order.filter(key => !this.hidden.includes(key));
  }

  metricVisible(key: string): boolean {
    return this.metrics.includes(key);
  }

  chartMetricVisible(key: string): boolean {
    return this.chartMetrics.includes(key);
  }

  static uidCounts(sites: JsonMap[]): KvItem[] {
    const counts = new Map<string, number>();
    for (const site of sites) {
      if (!ModelsSafe.bool(site, ['available']) || site['show_in_dash'] === false) continue;
      const uid = ModelsSafe.str(site, ['user_id', 'userId']).trim();
      if (uid && uid !== '0') counts.set(uid, (counts.get(uid) ?? 0) + 1);
    }
    const result: KvItem[] = [];
    counts.forEach((count, uid) => result.push(new KvItem({ 'name': uid, 'value': count })));
    return DashboardData.top(result);
  }
}

const LEVELS: number[] = [1, 10, 20, 30, 50, 100, 150, 200];
const NAMES: string[] = ['初窥门径', '星辰初现', '光耀九天', '龙腾九霄', '纵横天下', '天命之子', '九天霸主', '万界之尊'];

export const DESIGNATION_LEVELS: number[] = [1, 10, 20, 30, 50, 100, 150, 200];
export const DESIGNATION_NAMES: string[] =
  ['初窥门径', '星辰初现', '光耀九天', '龙腾九霄', '纵横天下', '天命之子', '九天霸主', '万界之尊'];

export class Designation {
  title: string;
  next: string;
  percent: number;
  constructor(count: number) {
    const index = LEVELS.filter(value => count >= value).length;
    this.title = index ? NAMES[index - 1] : '无称号';
    const last = LEVELS[index - 1] ?? 0;
    const goal = LEVELS[index];
    this.next = goal ? `再加入 ${goal - count} 个站点获得「${NAMES[index]}」` : '已达到最高称号';
    this.percent = goal ? Math.max(0, (count - last) * 100 / (goal - last)) : 100;
  }
}

export function accountAge(joined: string, weeks: boolean, now: number = Date.now()): string {
  const stamp = registrationTime(joined);
  if (!stamp || stamp > now) return '未登记';
  const days = Math.floor((now - stamp) / 86400000);
  if (weeks) return `${Math.floor(days / 7)} 周 ${days % 7} 天`;
  const years = Math.floor(days / 365);
  const months = Math.floor(days % 365 / 30);
  if (years && months) return `${years} 年 ${months} 个月`;
  if (years) return `${years} 年`;
  return months ? `${months} 个月` : `${days} 天`;
}

export function designationDetails(count: number): string[] {
  return DESIGNATION_LEVELS.map((minimum: number, index: number) =>
    DESIGNATION_NAMES[index] + ' · ' + minimum + ' 个站点' + (count >= minimum ? ' · 已解锁' : ''));
}
