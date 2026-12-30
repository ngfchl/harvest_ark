import { ModelsSafe, SiteInfo, SiteDailyStatus, parseNumeric } from './Models';
import { registrationTime } from './SiteTimeline';

type JsonMap = Record<string, Object>;

function strings(value?: Object): string[] {
  if (Array.isArray(value)) return (value as Object[]).filter(v => v !== null && v !== undefined).map(v => String(v));
  return value === null || value === undefined || value === '' ? [] : [String(value)];
}

export class SiteLevel {
  key: string;
  id: number;
  name: string;
  level: string;
  keep: boolean;
  graduation: boolean;
  rights: string;
  requirements: string[];
  uploaded: number;
  downloaded: number;
  weeks: number;
  ratio: number;
  torrents: number;
  score: number;
  bonus: number;

  constructor(key: string, row: JsonMap) {
    this.key = key;
    this.id = parseNumeric(row['level_id']);
    this.name = strings(row['name']).join(',').trim();
    this.level = strings(row['level']).join(',').trim();
    this.keep = ModelsSafe.bool(row, ['keep_account']);
    this.graduation = ModelsSafe.bool(row, ['graduation']);
    this.rights = strings(row['rights']).join(',');
    this.uploaded = sizeBytes(row['uploaded']);
    this.downloaded = sizeBytes(row['downloaded']);
    this.weeks = parseNumeric(row['days']);
    this.ratio = parseNumeric(row['ratio']);
    this.torrents = parseNumeric(row['torrents']);
    this.score = parseNumeric(row['score']);
    this.bonus = parseNumeric(row['bonus']);
    const labels: Record<string, string> = { 'days': '注册', 'uploaded': '上传', 'downloaded': '下载',
      'bonus': '魔力', 'score': '积分', 'ratio': '分享率', 'torrents': '发布', 'leeches': '下载任务', 'seeding_delta': '做种增量' };
    this.requirements = [];
    for (const field of Object.keys(labels)) {
      const value = strings(row[field]).join(',').trim();
      if (value && Number(value) !== 0) this.requirements.push(labels[field] + ' ' + value + (field === 'days' ? ' 周' : ''));
    }
  }

  displayName(): string {
    return this.name || this.level || this.key;
  }

  matches(name: string): boolean {
    return !!name && (name === this.key || name === this.displayName() || name === this.level);
  }
}

export function sizeBytes(raw?: Object): number {
  const match = /^(\d+(?:\.\d+)?)\s*([KMGTPE]?)(?:I?B)?$/i.exec(String(raw ?? '').replace(/,/g, '').trim());
  if (!match) return 0;
  const unit = match[2].toUpperCase();
  const n = Number(match[1]) * Math.pow(1024, unit ? 'KMGTPE'.indexOf(unit) + 1 : 0);
  return Number.isFinite(n) ? Math.trunc(n) : 0;
}

export function levelMilestone(levels: SiteLevel[], name: string): string {
  const current = levels.find(level => level.matches(name.trim()));
  if (!current) return '';
  const achieved = levels.filter(level => level.id > 0 && current.id > 0 ? level.id <= current.id : level === current);
  if (achieved.some(level => level.graduation)) return '毕业';
  return achieved.some(level => level.keep) ? '保号' : '';
}

export class LevelGoal {
  label: string;
  value: number;
  required: number;
  remaining: number;
  percent: number;
  bytes: boolean;
  suffix: string;

  constructor(label: string, value: number, required: number, bytes: boolean = false, suffix: string = '') {
    this.label = label;
    this.value = value;
    this.required = required;
    this.bytes = bytes;
    this.suffix = suffix;
    this.remaining = Math.max(0, required - value);
    this.percent = required > 0 ? Math.max(0, Math.min(100, value / required * 100)) : 0;
  }
}

export class SiteProgress {
  title: string = '';
  milestone: string = '';
  goals: LevelGoal[] = [];
  ordered: SiteLevel[] = [];

  constructor(levels: SiteLevel[], site: SiteInfo, now: number = Date.now()) {
    this.ordered = levels.slice().sort((a, b) => b.id - a.id);
    const current = this.ordered.find(level => level.matches(site.levelName.trim()));
    this.milestone = levelMilestone(this.ordered, site.levelName);
    if (!current || !site.latestDailyStatus) {
      this.title = '暂无可匹配的等级记录';
      return;
    }
    if (current.id === 0) {
      this.title = '特殊等级 · ' + current.displayName();
      return;
    }
    const next = this.ordered.filter(level => level.id !== 0 && level.id > current.id).pop();
    if (!next) {
      this.title = '已达到最高常规等级';
      return;
    }
    this.title = '下一等级 · ' + next.displayName();
    const status = site.latestDailyStatus;
    // 与 Flutter site_level_sheet 一致。未明确指定上传门槛时，按实际下载和最低下载中较大者换算。
    const up = next.uploaded || (next.downloaded > 0 && next.ratio > 0 ?
      Math.round(Math.max(next.downloaded, status.downloaded) * next.ratio) : 0);
    const joined = registrationTime(site.timeJoin);
    const days = joined && now >= joined ? Math.floor((now - joined) / 86400000) : -1;
    this.goals = [
      new LevelGoal('上传量', status.uploaded, up, true),
      new LevelGoal('下载量', status.downloaded, next.downloaded, true),
      new LevelGoal('做种积分', status.myScore, next.score),
      new LevelGoal('魔力值', status.myBonus, next.bonus),
      new LevelGoal('发种数', status.publish, next.torrents),
      new LevelGoal('注册时长', days, next.weeks * 7, false, ' 天'),
      new LevelGoal('分享率', status.ratio, next.ratio)
    ].filter(item => item.required > 0);
  }
}

export const SITE_METRICS: string[] = ['上传量', '下载量', '做种体积', '做种数', '魔力值', '做种积分', '分享率', '发种数'];

export class SiteTrend {
  days: SiteDailyStatus[];
  values: number[];
  max: number;
  bytes: boolean;
  constructor(site: SiteInfo, metric: number, limit: number) {
    const history = site.dailyStatus ?? {};
    this.days = Object.keys(history).sort().slice(-limit).map(key => history[key]);
    this.values = this.days.map(day => [day.uploaded, day.downloaded, day.seedVolume, day.seed,
      day.myBonus, day.myScore, day.ratio, day.publish][metric] ?? 0);
    this.max = Math.max(0, ...this.values);
    this.bytes = metric < 3;
  }
}
