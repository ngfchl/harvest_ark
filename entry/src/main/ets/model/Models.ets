import { canonicalTrackerHost } from './TrackerHost';

/** 数据模型与 JSON 解析，对应 modules 下各 model/*.dart */

export class User {
  id: number = 0;
  username: string = '';
  isActive: boolean = true;
  isStaff: boolean = false;
  isSuperuser: boolean = false;
  email: string = '';

  static fromJson(json: Record<string, Object>): User {
    const u = new User();
    u.id = Number(json['id'] ?? 0);
    u.username = String(json['username'] ?? '');
    u.isActive = ModelsSafe.bool(json, ['is_active', 'isActive']);
    u.isStaff = ModelsSafe.bool(json, ['is_staff', 'isStaff']);
    u.isSuperuser = ModelsSafe.bool(json, ['is_superuser', 'isSuperuser']);
    u.email = String(json['email'] ?? '');
    return u;
  }

  toJson(): Record<string, Object> {
    return {
      'id': this.id,
      'username': this.username,
      'is_active': this.isActive,
      'is_staff': this.isStaff,
      'is_superuser': this.isSuperuser,
      'email': this.email
    };
  }
}

/** PT 站点信息，对应 modules/site/model/site_info.dart（核心字段） */
export class SiteInfo {
  id: number = 0;
  site: string = '';
  name: string = '';
  url: string = '';
  color: string = '#0EA5E9';
  status: boolean = false;
  updateAt: string = '';
  signinAt: string = '';
  isSign: boolean = false;
  isRepeat: boolean = false;
  levelName: string = '';
  upload: number = 0;
  download: number = 0;
  bonus: number = 0;
  seedingSize: number = 0;
  signInfo: Record<string, Object> | null = null;
  dailyStatus: Record<string, SiteDailyStatus> | null = null;
  // 详情扩展字段（1:1 对应 site_info.dart）
  nickname: string = '';
  sortId: number = 0;
  tags: string[] = [];
  userId: string = '';
  username: string = '';
  email: string = '';
  passkey: string = '';
  authkey: string = '';
  proxy: string = '';
  mirror: string = '';
  rss: string = '';
  torrents: string = '';
  cookie: string = '';
  userAgent: string = '';
  localStorage: string = '';
  timeJoin: string = '';
  latestActive: string = '';
  mail: number = 0;
  notice: number = 0;
  // 功能开关（1:1 对应 site_info.dart）
  available: boolean = false;
  getInfo: boolean = false;
  repeatTorrents: boolean = false;
  brushFree: boolean = false;
  brushRss: boolean = false;
  packageFile: boolean = false;
  hrDiscern: boolean = false;
  searchTorrents: boolean = false;
  showInDash: boolean = false;

  static fromJson(json: Record<string, Object>): SiteInfo {
    const s = new SiteInfo();
    s.id = Number(json['id'] ?? 0);
    s.site = String(json['site'] ?? json['name'] ?? '');
    s.name = String(json['name'] ?? json['site'] ?? json['nickname'] ?? '');
    const url = json['url'];
    s.url = Array.isArray(url) ? String(url[0] ?? '') : String(url ?? '');
    s.color = String(json['color'] ?? '#0EA5E9');
    s.updateAt = String(json['updated_at'] ?? json['update_at'] ?? json['updateAt'] ?? '');
    s.signinAt = String(json['signin_at'] ?? json['signinAt'] ?? '');
    s.isSign = ModelsSafe.bool(json, ['sign_in', 'is_sign', 'isSign']);
    s.isRepeat = Boolean(json['is_repeat'] ?? json['isRepeat'] ?? false);
    s.levelName = String(json['level_name'] ?? json['levelName'] ?? '');
    s.upload = Number(json['uploaded'] ?? json['upload'] ?? 0);
    s.download = Number(json['downloaded'] ?? json['download'] ?? 0);
    s.bonus = Number(json['bonus'] ?? 0);
    s.seedingSize = Number(json['seeding_size'] ?? json['seedingSize'] ?? 0);
    // 详情扩展字段
    s.nickname = String(json['nickname'] ?? '');
    s.sortId = Number(json['sort_id'] ?? json['sortId'] ?? 0);
    s.tags = ModelsSafe.strList(json, ['tags']);
    s.userId = String(json['user_id'] ?? json['userId'] ?? '');
    s.username = String(json['username'] ?? '');
    s.email = String(json['email'] ?? '');
    s.passkey = String(json['passkey'] ?? '');
    s.authkey = String(json['authkey'] ?? '');
    s.proxy = String(json['proxy'] ?? '');
    s.mirror = String(json['mirror'] ?? '');
    s.rss = String(json['rss'] ?? '');
    s.torrents = String(json['torrents'] ?? '');
    s.cookie = String(json['cookie'] ?? '');
    s.userAgent = String(json['user_agent'] ?? json['userAgent'] ?? '');
    const storage = json['local_storage'] ?? json['localStorage'] ?? '';
    s.localStorage = typeof storage === 'string' ? storage : JSON.stringify(storage);
    s.timeJoin = String(json['time_join'] ?? json['timeJoin'] ?? '');
    s.latestActive = String(json['latest_active'] ?? json['latestActive'] ?? '');
    s.mail = Number(json['mail'] ?? 0);
    s.notice = Number(json['notice'] ?? 0);
    // 功能开关
    s.available = ModelsSafe.bool(json, ['available']);
    s.status = s.available;
    if (s.mirror.trim()) s.url = s.mirror.trim();
    s.getInfo = ModelsSafe.bool(json, ['get_info']);
    s.repeatTorrents = ModelsSafe.bool(json, ['repeat_torrents']);
    s.brushFree = ModelsSafe.bool(json, ['brush_free']);
    s.brushRss = ModelsSafe.bool(json, ['brush_rss']);
    s.packageFile = ModelsSafe.bool(json, ['package_file']);
    s.hrDiscern = ModelsSafe.bool(json, ['hr_discern']);
    s.searchTorrents = ModelsSafe.bool(json, ['search_torrents']);
    s.showInDash = json['show_in_dash'] === undefined || ModelsSafe.bool(json, ['show_in_dash']);
    const signInfo = json['sign_info'];
    if (signInfo !== null && signInfo !== undefined && typeof signInfo === 'object' && !Array.isArray(signInfo)) {
      s.signInfo = signInfo as Record<string, Object>;
    }
    const status = json['status'];
    if (status !== null && status !== undefined && typeof status === 'object' && !Array.isArray(status)) {
      const map: Record<string, SiteDailyStatus> = {};
      const statusMap = status as Record<string, Object>;
      for (const key of Object.keys(statusMap)) {
        const v = statusMap[key];
        if (v !== null && v !== undefined && typeof v === 'object' && !Array.isArray(v)) {
          const daily = SiteDailyStatus.fromJson(v as Record<string, Object>);
          daily.date = key;
          map[key] = daily;
        }
      }
      s.dailyStatus = map;
      const dates = Object.keys(map).sort();
      if (dates.length) {
        const latest = map[dates[dates.length - 1]];
        s.latestDailyStatus = latest;
        s.levelName = latest.myLevel;
        s.upload = latest.uploaded;
        s.download = latest.downloaded;
        s.seedingSize = latest.seedVolume;
        s.bonus = latest.myBonus;
      }
    }
    return s;
  }

  get todayKey(): string {
    const now = new Date();
    const y = now.getFullYear();
    const m = String(now.getMonth() + 1).padStart(2, '0');
    const d = String(now.getDate()).padStart(2, '0');
    return `${y}-${m}-${d}`;
  }

  /** 序列化（1:1 对应 site_info.dart toJson），用于站点配置更新 */
  toJson(): Record<string, Object> {
    const obj: Record<string, Object> = {
      'id': this.id,
      'site': this.site,
      'tags': this.tags,
      'local_storage': this.localStorage,
      'nickname': this.nickname,
      'sort_id': this.sortId,
      'user_id': this.userId,
      'username': this.username,
      'email': this.email,
      'passkey': this.passkey,
      'authkey': this.authkey,
      'cookie': this.cookie,
      'user_agent': this.userAgent,
      'rss': this.rss,
      'torrents': this.torrents,
      'available': this.available,
      'sign_in': this.isSign,
      'get_info': this.getInfo,
      'repeat_torrents': this.repeatTorrents,
      'brush_free': this.brushFree,
      'brush_rss': this.brushRss,
      'package_file': this.packageFile,
      'hr_discern': this.hrDiscern,
      'search_torrents': this.searchTorrents,
      'show_in_dash': this.showInDash,
      'proxy': this.proxy,
      'mirror': this.mirror,
      'time_join': this.timeJoin,
      'latest_active': this.latestActive,
      'mail': this.mail,
      'notice': this.notice
    };
    if (this.signInfo !== null) {
      obj['sign_info'] = this.signInfo;
    }
    return obj;
  }

  get signedToday(): boolean {
    if (this.signInfo === null) return false;
    return this.signInfo[this.todayKey] !== undefined;
  }

  // 解析时只排序一次，避免每次渲染或比较都修改被观察的对象。
  latestDailyStatus: SiteDailyStatus | null = null;

  get latestStatusUpdatedAt(): string {
    return this.latestDailyStatus?.updatedAt.trim() ?? '';
  }

  signRecord(date: string): SiteSignRecord {
    return new SiteSignRecord(this.signInfo?.[date]);
  }
}

export class SiteSignRecord {
  message: string;
  updatedAt: string;

  constructor(raw?: Object) {
    const data: Record<string, Object> = raw && typeof raw === 'object' ? raw as Record<string, Object> : {};
    const text = typeof raw === 'string' ? raw : String(data['info'] ?? '');
    const prefix = '签到返回信息：';
    const start = text.indexOf(prefix);
    this.message = (start < 0 ? text : text.substring(start + prefix.length)).trim();
    this.updatedAt = String(data['updated_at'] ?? '');
  }
}

export function parseNumeric(value: Object | null | undefined): number {
  if (typeof value !== 'number' && typeof value !== 'string') return 0;
  const n = Number(value);
  return Number.isFinite(n) ? n : 0;
}

/** 站点每日状态，对应 modules/site/model/site_info.dart 的 SiteDailyStatus */
export class SiteDailyStatus {
  date: string = '';
  seed: number = 0;
  leech: number = 0;
  myHr: string = '0';
  ratio: number = 0;
  publish: number = 0;
  myBonus: number = 0;
  myLevel: string = '';
  myScore: number = 0;
  uploaded: number = 0;
  seedDays: number = 0;
  bonusHour: number = 0;
  createdAt: string = '';
  downloaded: number = 0;
  invitation: number = 0;
  updatedAt: string = '';
  seedVolume: number = 0;

  static fromJson(json: Record<string, Object>): SiteDailyStatus {
    const s = new SiteDailyStatus();
    s.seed = Math.trunc(parseNumeric(json['seed']));
    s.leech = Math.trunc(parseNumeric(json['leech']));
    s.myHr = String(json['my_hr'] ?? '0');
    s.ratio = parseNumeric(json['ratio']);
    s.publish = Math.trunc(parseNumeric(json['publish']));
    s.myBonus = parseNumeric(json['my_bonus']);
    s.myLevel = String(json['my_level'] ?? '');
    s.myScore = parseNumeric(json['my_score']);
    s.uploaded = Math.trunc(parseNumeric(json['uploaded']));
    s.seedDays = Math.trunc(parseNumeric(json['seed_days']));
    s.bonusHour = parseNumeric(json['bonus_hour']);
    s.createdAt = String(json['created_at'] ?? '');
    s.downloaded = Math.trunc(parseNumeric(json['downloaded']));
    s.invitation = Math.trunc(parseNumeric(json['invitation']));
    s.updatedAt = String(json['updated_at'] ?? '');
    s.seedVolume = Math.trunc(parseNumeric(json['seed_volume']));
    return s;
  }
}

/** 下载器配置，对应 modules/download/model/downloader.dart */
export class Downloader {
  id: string = '';
  name: string = '';
  category: string = '';
  host: string = '';
  port: number = 0;
  protocol: string = 'http';
  sortId: number = 0;
  brush: boolean = false;
  torrentPath: string = '';
  savePath: string = '';
  url: string = '';
  username: string = '';
  password: string = '';
  clientType: string = 'qbittorrent';
  isActive: boolean = true;

  static fromJson(json: Record<string, Object>): Downloader {
    const d = new Downloader();
    d.id = String(json['id'] ?? '');
    d.name = String(json['name'] ?? '');
    d.category = String(json['category'] ?? '');
    d.host = String(json['host'] ?? '');
    d.port = Number(json['port'] ?? 0);
    d.protocol = String(json['protocol'] ?? 'http');
    d.sortId = Number(json['sort_id'] ?? 0);
    d.brush = ModelsSafe.bool(json, ['brush']);
    d.torrentPath = String(json['torrent_path'] ?? '');
    const prefs = json['prefs'] as Record<string, Object> | undefined;
    if (prefs) {
      d.savePath = ModelsSafe.str(prefs, ['save_path', 'savePath', 'download-dir', 'download_dir', 'downloadDir']);
    }
    d.url = String(json['external_host'] ?? json['url'] ?? '');
    d.username = String(json['username'] ?? '');
    // 编辑时仅提交新输入的密码，列表及预加载缓存不持有服务端密码。
    d.clientType = String(json['client_type'] ?? json['clientType'] ??
      (d.category.toLowerCase() === 'tr' ? 'transmission' : 'qbittorrent')).toLowerCase();
    d.isActive = json['is_active'] === undefined && json['isActive'] === undefined ||
      ModelsSafe.bool(json, ['is_active', 'isActive']);
    return d;
  }

  get participates(): boolean {
    return !this.brush;
  }

  /** WS 推送用的 key，格式: name-id-category（对应 Flutter wsKey） */
  get wsKey(): string {
    return `${this.name}-${this.id}-${this.category}`;
  }

  /** 匹配 WebSocket 数据 key（对应 Flutter 匹配逻辑） */
  matchesWsKey(wsKey: string): boolean {
    const lower = wsKey.toLowerCase();
    return lower === this.wsKey.toLowerCase() || lower === this.id.toLowerCase();
  }
}

/** 计划任务，对应 modules/task/model/schedule.dart */
export class ScheduleTask {
  id: number = 0;
  name: string = '';
  task: string = '';
  description: string = '';
  crontabId: number = 0;
  crontab: CrontabItem | null = null;
  args: string = '[]';
  kwargs: string = '{}';
  enabled: boolean = true;

  static fromJson(json: Record<string, Object>): ScheduleTask {
    const t = new ScheduleTask();
    t.id = Number(json['id'] ?? 0);
    t.name = String(json['name'] ?? '');
    t.task = String(json['task'] ?? '');
    t.description = String(json['description'] ?? '');
    t.crontabId = Number(json['crontab_id'] ?? 0);
    t.args = String(json['args'] ?? '[]');
    t.kwargs = String(json['kwargs'] ?? '{}');
    t.enabled = json['enabled'] === undefined ? true : ModelsSafe.bool(json, ['enabled']);
    const crontabJson = json['crontab'];
    if (crontabJson !== null && crontabJson !== undefined && typeof crontabJson === 'object') {
      t.crontab = CrontabItem.fromJson(crontabJson as Record<string, Object>);
      t.crontabId = t.crontabId || t.crontab.id;
    }
    return t;
  }

  toJson(): Record<string, Object> {
    const obj: Record<string, Object> = {
      'name': this.name,
      'task': this.task,
      'description': this.description,
      'args': this.args,
      'kwargs': this.kwargs,
      'enabled': this.enabled
    };
    if (this.id > 0) {
      obj['id'] = this.id;
    }
    if (this.crontab) {
      obj['crontab'] = this.crontab.toJson();
    } else if (this.crontabId > 0) {
      obj['crontab_id'] = this.crontabId;
    }
    return obj;
  }
}

/** Crontab 表达式，对应 modules/task/model/crontab.dart */
export class CrontabItem {
  id: number = 0;
  express: string = '';
  minute: string = '*';
  hour: string = '*';
  dayOfMonth: string = '*';
  monthOfYear: string = '*';
  dayOfWeek: string = '*';

  static fromJson(json: Record<string, Object>): CrontabItem {
    const c = new CrontabItem();
    c.id = Number(json['id'] ?? 0);
    c.express = String(json['express'] ?? '');
    c.minute = String(json['minute'] ?? '*');
    c.hour = String(json['hour'] ?? '*');
    c.dayOfMonth = String(json['day_of_month'] ?? json['dayOfMonth'] ?? '*');
    c.monthOfYear = String(json['month_of_year'] ?? json['monthOfYear'] ?? '*');
    c.dayOfWeek = String(json['day_of_week'] ?? json['dayOfWeek'] ?? '*');
    return c;
  }

  toJson(): Record<string, Object> {
    return {
      'id': this.id, 'express': '', 'minute': this.minute, 'hour': this.hour,
      'day_of_month': this.dayOfMonth, 'month_of_year': this.monthOfYear, 'day_of_week': this.dayOfWeek
    };
  }

  get expression(): string {
    return [this.minute, this.hour, this.dayOfMonth, this.monthOfYear, this.dayOfWeek].join(' ');
  }

  static parse(input: string, id: number): CrontabItem | null {
    const fields = input.trim().split(/\s+/);
    const minimum = [0, 0, 1, 1, 0];
    const maximum = [59, 23, 31, 12, 7];
    if (fields.length !== 5) {
      return null;
    }
    for (let index = 0; index < fields.length; index++) {
      for (const part of fields[index].split(',')) {
        if (!/^(\*|\d+(-\d+)?)(\/\d+)?$/.test(part)) {
          return null;
        }
        const step = part.split('/');
        if (step.length > 1 && !(Number(step[1]) > 0 && Number.isSafeInteger(Number(step[1])))) {
          return null;
        }
        if (step[0] !== '*') {
          const range = step[0].split('-').map(value => Number(value));
          if (range.some(value => value < minimum[index] || value > maximum[index]) ||
            (range.length > 1 && range[0] > range[1])) {
            return null;
          }
        }
      }
    }
    const cron = new CrontabItem();
    cron.id = id;
    cron.minute = fields[0];
    cron.hour = fields[1];
    cron.dayOfMonth = fields[2];
    cron.monthOfYear = fields[3];
    cron.dayOfWeek = fields[4];
    return cron;
  }

  get readableExpress(): string {
    return describeCron(this.expression);
  }
}

export function describeCron(input: string): string {
  const fields = input.trim().split(/\s+/);
  if (fields.length !== 5) return 'Cron 表达式无效';
  const minute = fields[0];
  const hour = fields[1];
  const day = fields[2];
  const month = fields[3];
  const weekday = fields[4];
  const number = (value: string): number => /^\d+$/.test(value) ? Number(value) : -1;
  const m = number(minute);
  const h = number(hour);
  if (minute === '*' && hour === '*' && day === '*' && month === '*' && weekday === '*') return '每分钟运行';
  const stepMinute = /^\*\/(\d+)$/.exec(minute);
  if (stepMinute && hour === '*' && day === '*' && month === '*' && weekday === '*') {
    return '每隔 ' + stepMinute[1] + ' 分钟运行';
  }
  if (m >= 0 && hour === '*' && day === '*' && month === '*' && weekday === '*') {
    return m === 0 ? '每小时整点运行' : '每小时第 ' + m + ' 分钟运行';
  }
  const stepHour = m >= 0 ? /^\*\/(\d+)$/.exec(hour) : null;
  if (m >= 0 && stepHour && day === '*' && month === '*' && weekday === '*') {
    return '每隔 ' + stepHour[1] + ' 小时运行' + (m ? '，第 ' + m + ' 分钟' : '，整点');
  }
  if (m >= 0 && h >= 0 && day === '*' && month === '*') {
    const time = h + ' 点' + (m ? ' ' + m + ' 分' : '整');
    if (weekday === '*') return '每天 ' + time + '运行';
    if (weekday === '1-5') return '工作日 ' + time + '运行';
    const names: string[] = ['日', '一', '二', '三', '四', '五', '六', '日'];
    const week = number(weekday);
    if (week >= 0 && week <= 7) return '每周' + names[week] + ' ' + time + '运行';
  }
  if (m >= 0 && h >= 0 && /^\d+$/.test(day) && month === '*' && weekday === '*') {
    return '每月 ' + Number(day) + ' 日 ' + h + ' 点' + (m ? ' ' + m + ' 分' : '整') + '运行';
  }
  return '按 Cron 表达式运行 · ' + fields.join(' ');
}

/** 任务执行记录，对应 modules/task/model/task_result.dart */
export class TaskResult {
  id: string = '';
  taskId: string = '';
  name: string = '';
  status: string = '';
  summary: string = '';
  createdAt: string = '';
  finishedAt: string = '';

  static fromJson(json: Record<string, Object>): TaskResult {
    const r = new TaskResult();
    r.taskId = TaskResult.stringValue(json, ['task_id', 'taskId', 'celery_task_id', 'celeryTaskId', 'uuid']);
    r.id = TaskResult.stringValue(json, ['id', 'result_id', 'resultId']);
    r.name = TaskResult.stringValue(json, ['name', 'task_name', 'taskName', 'task']);
    r.status = TaskResult.stringValue(json, ['status', 'state', 'result_status', 'resultStatus']);
    r.summary = TaskResult.summary(json);
    r.createdAt = TaskResult.date(json, ['created_at', 'createdAt', 'date_created', 'dateCreated', 'started_at', 'startedAt', 'timestamp']);
    r.finishedAt = TaskResult.date(json, ['updated_at', 'updatedAt', 'date_done', 'dateDone', 'finished_at', 'finishedAt', 'completed_at', 'completedAt']);
    if (r.id.length === 0) {
      r.id = r.taskId;
    }
    if (r.taskId.length === 0) {
      r.taskId = r.id;
    }
    return r;
  }

  get displayId(): string {
    return this.taskId.length > 0 ? this.taskId : this.id;
  }

  get isSuccess(): boolean {
    const v = this.status.toLowerCase();
    return v === 'success' || v === 'succeeded' || v === 'done';
  }

  get isFailure(): boolean {
    const v = this.status.toLowerCase();
    return v === 'failure' || v === 'failed' || v === 'error' || v === 'revoked';
  }

  get active(): boolean {
    return ['started', 'running', 'progress', 'retry', 'pending', 'queued', 'received'].includes(this.status.toLowerCase());
  }

  get label(): string {
    const status = this.status.toLowerCase();
    if (status === 'revoked') {
      return '已撤销';
    }
    if (this.active) {
      return ['pending', 'queued', 'received'].includes(status) ? '等待中' : '执行中';
    }
    return this.isSuccess ? '成功' : this.isFailure ? '失败' : this.status || '未知';
  }

  private static date(json: Record<string, Object>, keys: string[]): string {
    const value = TaskResult.stringValue(json, keys);
    if (!value || value.startsWith('0001')) {
      return '';
    }
    const date = /^\d+$/.test(value) ? new Date(Number(value) * (value.length > 11 ? 1 : 1000)) : new Date(value);
    if (!Number.isFinite(date.getTime())) {
      return value;
    }
    const pad = (part: number): string => String(part).padStart(2, '0');
    return `${date.getFullYear()}-${pad(date.getMonth() + 1)}-${pad(date.getDate())} ${pad(date.getHours())}:${pad(date.getMinutes())}:${pad(date.getSeconds())}`;
  }

  private static stringValue(json: Record<string, Object>, keys: string[]): string {
    for (const key of keys) {
      const value = json[key];
      if (value !== null && value !== undefined) {
        const text = String(value).trim();
        if (text.length > 0) {
          return text;
        }
      }
    }
    return '';
  }

  private static summary(json: Record<string, Object>): string {
    for (const key of ['summary', 'message', 'result', 'retval', 'traceback', 'error', 'output', 'stdout', 'stderr', 'content', 'detail', 'details']) {
      const value = json[key];
      if (value === null || value === undefined) {
        continue;
      }
      if (typeof value === 'string') {
        const result = value.trim();
        if (result && result !== json['name'] && result !== json['task_name']) {
          return result;
        }
        continue;
      }
      if (typeof value === 'object') {
        try {
          return JSON.stringify(value);
        } catch (e) {
          return String(value);
        }
      }
      const text = String(value).trim();
      if (text.length > 0) {
        return text;
      }
    }
    return '';
  }
}

/** 影视资讯条目，对应 news/tmdb/model/media_item.dart */
export class MediaItem {
  id: number = 0;
  mediaType: string = '';
  title: string = '';
  poster: string = '';
  overview: string = '';
  rating: number = 0;
  date: string = '';
  imdbId: string = '';

  knownFor: MediaItem[] = [];
  department: string = '';

  static fromList(json: Object | null, includeWorks: boolean = true): MediaItem[] {
    if (!Array.isArray(json)) return [];
    const arr = json as Array<Record<string, Object>>;
    return arr.filter(item => !!item && typeof item === 'object' && !Array.isArray(item)).map(item => {
      const m = new MediaItem();
      m.id = parseNumeric(item['id']);
      m.mediaType = String(item['media_type'] || (item['known_for'] || item['known_for_department'] ? 'person' :
        item['first_air_date'] !== undefined ? 'tv' : 'movie'));
      m.title = String(item['title'] || item['name'] || item['original_title'] || item['original_name'] || '').trim();
      m.poster = String(item['poster'] || item['poster_path'] || item['profile_path'] || item['still_path'] || '');
      m.overview = String(item['overview'] || item['biography'] || '');
      m.department = String(item['known_for_department'] || item['department'] || '');
      m.rating = parseNumeric(item['rating'] || item['vote_average']);
      m.date = String(item['date'] || item['release_date'] || item['first_air_date'] || item['air_date'] || '');
      m.imdbId = String(item['imdb_id'] || item['imdbId'] || item['imdb'] || item['imdbID'] || '').trim();
      if (includeWorks && m.mediaType === 'person') m.knownFor = MediaItem.fromList(item['known_for'], false);
      return m;
    });
  }
}

/** 站点通知记录，对应 modules/notice/model/notice_history.dart */
export class NoticeItem {
  id: number = 0;
  title: string = '';
  content: string = '';
  url: string = '';
  createdAt: string = '';
  read: boolean = false;

  static extract(raw: Object): NoticeItem[] {
    if (Array.isArray(raw)) return NoticeItem.fromList(raw);
    if (!raw || typeof raw !== 'object') return [];
    const wrap = raw as Record<string, Object>;
    for (const key of ['results', 'list', 'items', 'records', 'data']) {
      const nested = wrap[key];
      if (Array.isArray(nested)) return NoticeItem.fromList(nested);
      if (nested && typeof nested === 'object') {
        const deep = NoticeItem.extract(nested);
        if (deep.length) return deep;
      }
    }
    return [];
  }

  static fromList(json: Object | null): NoticeItem[] {
    if (json === null || json === undefined) {
      return [];
    }
    const arr = json as Array<Record<string, Object>>;
    const list = arr.filter(item => !!item && typeof item === 'object').map(item => {
      const n = new NoticeItem();
      n.id = Number(item['id'] ?? 0);
      n.title = String(item['title'] ?? '');
      n.content = String(item['content'] ?? '');
      n.url = String(item['url'] ?? '');
      n.createdAt = String(item['created_at'] ?? item['create_time'] ?? item['created'] ?? item['createdAt'] ?? '');
      n.read = NoticeItem.parseIsRead(item);
      return n;
    });
    const unique = new Map<number, NoticeItem>();
    const withoutId: NoticeItem[] = [];
    for (const item of list) {
      if (!Number.isSafeInteger(item.id) || item.id <= 0) {
        withoutId.push(item);
        continue;
      }
      const existing = unique.get(item.id);
      if (!existing || (existing.read && !item.read)) unique.set(item.id, item);
    }
    return Array.from(unique.values()).concat(withoutId);
  }

  private static parseIsRead(item: Record<string, Object>): boolean {
    for (const key of ['is_read', 'isRead', 'read', 'readed', 'has_read']) {
      if (item[key] !== undefined && item[key] !== null) {
        return ModelsSafe.bool(item, [key]);
      }
    }
    const readAt = item['read_at'] ?? item['readAt'] ?? item['read_time'] ?? item['readTime'];
    return readAt !== undefined && readAt !== null && String(readAt).length > 0;
  }
}

/** 豆瓣影视条目，对应 modules/news/douban/model/*.dart 的统一展示字段 */
export class DoubanItem {
  cookie: string = '';
  kind: string = '';
  id: string = '';
  title: string = '';
  poster: string = '';
  rating: string = '';
  subtitle: string = '';
  year: string = '';
  imdbId: string = '';

  static fromSearch(json: Record<string, Object>): DoubanItem {
    const target = (json['target'] ?? json) as Record<string, Object>;
    const item = DoubanItem.fromNowPlaying(target);
    item.id = item.id || String(json['target_id'] ?? '');
    const kind = String(json['target_type'] || target['type'] || json['layout'] || '');
    if (['celebrity', 'person'].includes(kind) || json['layout'] === 'person') item.kind = 'person';
    else if (kind === 'movie' || kind === 'tv') item.kind = kind;
    item.title = item.title || String(target['name'] || '');
    item.poster = String(target['cover_url'] || item.poster || target['avatar_url'] || '');
    item.cookie = ModelsSafe.str(json, ['cookie']) || ModelsSafe.str(target, ['cookie']) || item.cookie;
    item.subtitle = item.subtitle || String(target['abstract'] ?? json['type_name'] ?? '');
    item.imdbId = ModelsSafe.str(target, ['imdb_id', 'imdbId', 'imdb']) || ModelsSafe.str(json, ['imdb_id', 'imdbId', 'imdb']);
    return item;
  }

  static fromTop(json: Record<string, Object>): DoubanItem {
    const d = new DoubanItem();
    const match = String(json['douban_url'] ?? '').match(/subject\/(\d+)/);
    d.id = String(json['id'] ?? match?.[1] ?? '');
    d.title = String(json['title'] ?? '');
    d.poster = String(json['poster'] ?? '');
    d.cookie = ModelsSafe.str(json, ['cookie']);
    d.rating = String(json['rating_num'] ?? json['rating'] ?? '');
    const subs = json['quote'] || json['subtitle'];
    if (Array.isArray(subs)) {
      d.subtitle = (subs as Array<string>).join(' / ');
    } else if (subs !== null && subs !== undefined) {
      d.subtitle = String(subs);
    }
    return d;
  }

  static fromHot(json: Record<string, Object>): DoubanItem {
    const d = new DoubanItem();
    d.id = String(json['id'] ?? '');
    d.title = String(json['title'] ?? '');
    d.poster = String(json['cover'] ?? json['poster'] ?? '');
    d.cookie = ModelsSafe.str(json, ['cookie']);
    d.rating = String(json['rate'] ?? '');
    d.subtitle = String(json['episodes_info'] ?? '');
    return d;
  }

  static fromNowPlaying(json: Record<string, Object>): DoubanItem {
    const d = new DoubanItem();
    d.id = String(json['id'] ?? '');
    d.title = String(json['title'] ?? '');
    const cover = json['cover'];
    if (cover !== null && cover !== undefined && typeof cover === 'object') {
      d.poster = String((cover as Record<string, Object>)['url'] ?? '');
    }
    const rating = json['rating'];
    if (rating !== null && rating !== undefined && typeof rating === 'object') {
      d.rating = String((rating as Record<string, Object>)['value'] ?? '');
    }
    d.year = String(json['year'] ?? json['release_date'] ?? '');
    d.cookie = ModelsSafe.str(json, ['cookie']);
    d.subtitle = String(json['card_subtitle'] ?? '');
    d.imdbId = ModelsSafe.str(json, ['imdb_id', 'imdbId', 'imdb']);
    return d;
  }

  static fromRank(json: Record<string, Object>): DoubanItem {
    const d = new DoubanItem();
    d.id = String(json['id'] ?? '');
    d.title = String(json['title'] ?? '');
    d.poster = String(json['cover_url'] ?? json['poster'] ?? '');
    d.rating = String(json['score'] ?? '');
    const types = json['types'];
    if (Array.isArray(types)) {
      d.subtitle = (types as Array<string>).join(' / ');
    }
    d.year = String(json['release_date'] ?? '');
    d.cookie = ModelsSafe.str(json, ['cookie']);
    return d;
  }

  static fromList(json: Object | null, parser: (item: Record<string, Object>) => DoubanItem): DoubanItem[] {
    if (json === null || json === undefined) {
      return [];
    }
    const arr = json as Array<Record<string, Object>>;
    return arr.map(parser);
  }
}

/** 下载器实时速度数据，对应 modules/download/model/downloader_speed.dart */
export class DownloaderSpeedData {
  downloaderId: string = '';
  info: DownloaderInfo = new DownloaderInfo();
  online: boolean = false;
  available: boolean = false;

  static fromJson(id: string, json: Record<string, Object>): DownloaderSpeedData {
    const d = new DownloaderSpeedData();
    d.downloaderId = id;
    // WS 帧结构: {data: {info: {...}, prefs: {...}}, online: bool}
    d.online = (json['online'] === undefined || ModelsSafe.bool(json, ['online'])) &&
      (json['succeed'] === undefined || ModelsSafe.bool(json, ['succeed']));
    if (!d.online || json['status_error']) return d;
    const payload = DownloaderSpeedData.pick(json, ['data']) ?? json;
    const infoJson = DownloaderSpeedData.pick(payload, ['info', 'status', 'server_state']) ?? payload;
    const prefs = DownloaderSpeedData.pick(payload, ['prefs', 'preferences']);
    d.available = !payload['status_error'] && ['dl_info_speed', 'up_info_speed', 'downloadSpeed', 'uploadSpeed',
      'download_speed', 'upload_speed', 'dl_speed', 'up_speed', 'torrentCount', 'torrent_count', 'torrents_num']
      .some(key => infoJson[key] !== undefined);
    if (!d.available) return d;
    d.info = DownloaderInfo.fromJson(infoJson, prefs ?? {});
    if (!d.info.version) {
      d.info.version = ModelsSafe.str(payload, ['version', 'qb_version', 'app_version']);
    }
    return d;
  }

  private static pick(obj: Record<string, Object>, keys: string[]): Record<string, Object> | null {
    for (const k of keys) {
      const v = obj[k];
      if (v !== null && v !== undefined && typeof v === 'object') {
        return v as Record<string, Object>;
      }
    }
    return null;
  }
}

/** 下载器实时信息摘要，对应 modules/download/model/downloader_speed.dart 的 DownloaderInfo */
export class DownloaderInfo {
  downloadSpeed: number = 0;
  uploadSpeed: number = 0;
  activeTorrentCount: number = 0;
  totalTorrentCount: number = 0;
  pausedTorrentCount: number = 0;
  freeSpace: number = 0;
  ratio: number = 0;
  downloadedSession: number = 0;
  uploadedSession: number = 0;
  connectionStatus: string = '';
  version: string = '';
  uploadLimit: number = 0;
  downloadLimit: number = 0;
  alternativeSpeedKnown: boolean = false;
  alternativeSpeedEnabled: boolean = false;

  static fromJson(json: Record<string, Object>, prefs: Record<string, Object> = {}): DownloaderInfo {
    const i = new DownloaderInfo();
    // qBittorrent 字段: dl_info_speed / up_info_speed / alltime_dl / alltime_ul / global_ratio / torrentNum...
    // Transmission 字段: downloadSpeed / uploadSpeed / cumulative-stats.downloadedBytes... / torrentCount...
    i.downloadSpeed = Number(json['dl_info_speed'] ?? json['downloadSpeed'] ?? json['download_speed'] ?? json['dl_speed'] ?? 0);
    i.uploadSpeed = Number(json['up_info_speed'] ?? json['uploadSpeed'] ?? json['upload_speed'] ?? json['up_speed'] ?? 0);
    i.activeTorrentCount = Number(json['active_torrents'] ?? json['activeTorrentCount'] ?? json['active_torrent_count'] ?? 0);
    // 总数：QB 用 torrents_num / QB 也有 total；TR 用 torrentCount
    i.totalTorrentCount = Number(json['torrents_num'] ?? json['torrentCount'] ?? json['totalTorrentCount'] ?? json['torrent_count'] ?? 0);
    i.pausedTorrentCount = Number(json['paused_torrents'] ?? json['pausedTorrentCount'] ?? json['paused_torrent_count'] ?? 0);
    i.freeSpace = Number(json['free_space_on_disk'] ?? json['freeSpace'] ?? prefs['download-dir-free-space'] ?? prefs['download_dir_free_space'] ?? 0);
    // 分享率：QB 用 global_ratio / real_share_ratio；TR 无直接字段
    i.ratio = Number(json['global_ratio'] ?? json['real_share_ratio'] ?? json['ratio'] ?? 0);
    // 累计：QB 用 alltime_dl / alltime_ul；TR 用 cumulative-stats.downloadedBytes / uploadedBytes
    i.downloadedSession = DownloaderInfo.cumulative(json, ['alltime_dl', 'downloadedSession', 'total_downloaded']);
    i.uploadedSession = DownloaderInfo.cumulative(json, ['alltime_ul', 'uploadedSession', 'total_uploaded']);
    i.connectionStatus = String(json['connection_status'] ?? json['connectionStatus'] ?? '');
    i.version = ModelsSafe.str(prefs, ['version', 'qb_version', 'app_version']) || String(json['version'] ?? '');
    const alternateKeys = ['use_alt_speed_limits', 'useAlternativeSpeedLimits', 'alternative_speed_enabled',
      'alternativeSpeedEnabled', 'alt-speed-enabled', 'alt_speed_enabled', 'altSpeedEnabled', 'slow_mode', 'slowMode'];
    const mode = alternateKeys.some(key => json[key] !== undefined) ? json : prefs;
    i.alternativeSpeedKnown = alternateKeys.some(key => mode[key] !== undefined && mode[key] !== null);
    i.alternativeSpeedEnabled = ModelsSafe.bool(mode, alternateKeys);
    const tr = ['speed-limit-up-enabled', 'speed-limit-down-enabled', 'alt-speed-enabled',
      'speed_limit_up_enabled', 'speed_limit_down_enabled', 'alt_speed_enabled'].some(key => prefs[key] !== undefined);
    if (tr) {
      const units = prefs['units'] as Record<string, Object> | undefined;
      const unit = Number(units?.['speed-bytes'] ?? units?.['speed_bytes']) === 1024 ? 1024 : 1000;
      i.uploadLimit = unit * DownloaderInfo.trLimit(prefs, 'up', i.alternativeSpeedEnabled);
      i.downloadLimit = unit * DownloaderInfo.trLimit(prefs, 'down', i.alternativeSpeedEnabled);
    } else {
      // qB 的实时上限为 B/s，显式 0 表示不限速。只有字段缺失才回退到偏好。
      i.uploadLimit = parseNumeric(json['up_rate_limit'] ?? json['up_limit'] ?? json['uploadLimit'] ??
        json['upload_speed_limit'] ?? prefs[i.alternativeSpeedEnabled ? 'alt_up_limit' : 'up_limit']);
      i.downloadLimit = parseNumeric(json['dl_rate_limit'] ?? json['dl_limit'] ?? json['downloadLimit'] ??
        json['download_speed_limit'] ?? prefs[i.alternativeSpeedEnabled ? 'alt_dl_limit' : 'dl_limit']);
    }
    return i;
  }

  private static trLimit(prefs: Record<string, Object>, direction: string, alternate: boolean): number {
    const key = (alternate ? 'alt-speed-' : 'speed-limit-') + direction;
    const alias = key.replace(/-/g, '_');
    if (!alternate && !ModelsSafe.bool(prefs, [key + '-enabled', alias + '_enabled'])) return 0;
    return parseNumeric(prefs[key] ?? prefs[alias]);
  }

  private static cumulative(json: Record<string, Object>, keys: string[]): number {
    const stats = (json['cumulative-stats'] ?? json['cumulative_stats']) as Record<string, Object> | undefined;
    const down = keys[0] === 'alltime_dl';
    const key = keys.find(name => json[name] !== undefined);
    if (key) return parseNumeric(json[key]);
    return parseNumeric(down ? stats?.['downloadedBytes'] ?? stats?.['downloaded_bytes'] :
      stats?.['uploadedBytes'] ?? stats?.['uploaded_bytes']);
  }
}

/** Tracker 统计，对应 torrents/model/torrent_model.dart 的 TrackerStat */
export class TrackerStat {
  id: number = 0;
  host: string = '';
  sitename: string = '';
  announce: string = '';
  seederCount: number = 0;
  leecherCount: number = 0;
  isBackup: boolean = false;

  static fromJson(json: Record<string, Object>): TrackerStat {
    const t = new TrackerStat();
    t.id = ModelsSafe.number(json, ['id']);
    t.host = ModelsSafe.str(json, ['host']);
    t.sitename = ModelsSafe.str(json, ['sitename', 'site_name']);
    t.announce = ModelsSafe.str(json, ['announce']);
    t.seederCount = ModelsSafe.number(json, ['seederCount', 'seeder_count', 'seeds']);
    t.leecherCount = ModelsSafe.number(json, ['leecherCount', 'leecher_count', 'leeches']);
    t.isBackup = ModelsSafe.bool(json, ['isBackup', 'is_backup']);
    return t;
  }
}

/** 种子条目，对应 torrents/model/torrent_model.dart 的 Torrent（QB/TR 双格式兼容） */
export class Torrent {
  id: number = 0;
  name: string = '';
  category: string = '';
  hashString: string = '';
  percentDone: number = 0;
  status: number = 0; // 0停止 1等校验 2校验中 3等下载 4下载中 5等做种 6做种中
  rateDownload: number = 0;
  rateUpload: number = 0;
  sizeWhenDone: number = 0;
  downloadedEver: number = 0;
  uploadedEver: number = 0;
  uploadRatio: number = 0;
  queuePosition: number = 0;
  isFinished: boolean = false;
  leftUntilDone: number = 0;
  error: number = 0;
  errorString: string = '';
  downloadDir: string = '';
  labels: string[] = [];
  trackerHost: string = '';
  trackerHosts: string[] = [];
  addedAt: number = 0;
  magnet: string = '';
  tracker: string = '';
  forceStart: boolean = false;
  autoManagement: boolean = false;

  get identity(): string {
    return this.hashString.toLowerCase() || `id:${this.id}`;
  }

  /** 解析 status：TR 用 0-6 数字，QB 用 state 字符串（对应 _parseStatus） */
  static parseStatus(v: Object | undefined | null): number {
    if (v === null || v === undefined) {
      return 0;
    }
    if (typeof v === 'number') {
      return Math.trunc(v);
    }
    const state = String(v).trim();
    const parsed = parseInt(state);
    if (!Number.isNaN(parsed)) {
      return parsed;
    }
    switch (state) {
      case 'metaDL':
      case 'forcedMetaDL':
      case 'downloading':
      case 'forcedDL':
        return 4;
      case 'queuedDL':
      case 'stalledDL':
        return 3;
      case 'uploading':
      case 'forcedUP':
        return 6;
      case 'queuedUP':
      case 'stalledUP':
        return 5;
      case 'checkingDL':
      case 'checkingUP':
      case 'checkingResumeData':
      case 'allocating':
      case 'moving':
        return 2;
      case 'queuedForChecking':
      case 'checking':
        return 1;
      default:
        return 0;
    }
  }

  static fromJson(json: Record<string, Object>): Torrent {
    const t = new Torrent();
    t.id = ModelsSafe.number(json, ['id']);
    t.name = ModelsSafe.str(json, ['name']);
    t.category = ModelsSafe.str(json, ['category']);
    t.hashString = ModelsSafe.str(json, ['hashString', 'hash_string', 'hash', 'infohash_v1', 'infoHash', 'info_hash', 'torrent_hash']);
    t.percentDone = ModelsSafe.number(json, ['percentDone', 'progress', 'percent_done']);
    t.status = Torrent.parseStatus(json['status'] ?? json['state']);
    t.rateDownload = ModelsSafe.number(json, ['rateDownload', 'rate_download', 'dlspeed', 'download_speed']);
    t.rateUpload = ModelsSafe.number(json, ['rateUpload', 'rate_upload', 'upspeed', 'upload_speed']);
    t.sizeWhenDone = ModelsSafe.number(json, ['sizeWhenDone', 'size_when_done', 'size', 'total_size', 'completed']);
    t.downloadedEver = ModelsSafe.number(json, ['downloadedEver', 'downloaded_ever', 'downloaded', 'total_downloaded']);
    t.uploadedEver = ModelsSafe.number(json, ['uploadedEver', 'uploaded_ever', 'uploaded', 'total_uploaded']);
    t.uploadRatio = ModelsSafe.number(json, ['uploadRatio', 'upload_ratio', 'ratio']);
    t.queuePosition = ModelsSafe.number(json, ['queuePosition', 'queue_position', 'priority', 'queueId', 'queue_id']);
    t.isFinished = ModelsSafe.bool(json, ['isFinished', 'is_finished']);
    t.leftUntilDone = ModelsSafe.number(json, ['leftUntilDone', 'left_until_done', 'amount_left']);
    // 错误：数值非 0，或 QB state 为 error/missingFiles
    t.error = ModelsSafe.number(json, ['error']);
    const stateStr = json['state'] !== undefined && json['state'] !== null ? String(json['state']) : '';
    if (t.error === 0 && (stateStr === 'error' || stateStr === 'missingFiles')) {
      t.error = 1;
    }
    t.errorString = ModelsSafe.str(json, ['errorString', 'error_string']);
    t.downloadDir = ModelsSafe.str(json, ['downloadDir', 'download_dir', 'save_path', 'download_path']);
    t.labels = ModelsSafe.strList(json, ['labels', 'tags']);
    t.addedAt = ModelsSafe.number(json, ['added_on', 'addedDate', 'added_date']);
    t.magnet = ModelsSafe.str(json, ['magnet_uri', 'magnet_link', 'magnetLink']);
    t.forceStart = ModelsSafe.bool(json, ['force_start', 'forceStart']);
    t.autoManagement = ModelsSafe.bool(json, ['auto_tmm', 'autoTMM']);
    t.tracker = ModelsSafe.str(json, ['tracker', 'trackerUrl']);
    const rawTrackers = json['trackerStats'] ?? json['tracker_stats'] ?? json['trackers'];
    if (Array.isArray(rawTrackers) && rawTrackers.length > 0) {
      const first = (rawTrackers[0] as Record<string, Object>);
      if (first !== null && typeof first === 'object') {
        t.trackerHost = ModelsSafe.str(first, ['host', 'sitename']);
        t.tracker = t.tracker || ModelsSafe.str(first, ['announce', 'url']);
      }
    }
    if (t.trackerHost.length === 0) {
      t.trackerHost = t.tracker;
    }
    t.trackerHosts = ModelsSafe.strList(json, ['trackerHosts']);
    t.trackerHost = canonicalTrackerHost(t.trackerHost);
    const normalizedHosts: string[] = [];
    t.trackerHosts.forEach((host: string) => {
      const normalized = canonicalTrackerHost(host);
      if (normalized && !normalizedHosts.includes(normalized)) normalizedHosts.push(normalized);
    });
    if (t.trackerHost && !normalizedHosts.includes(t.trackerHost)) normalizedHosts.unshift(t.trackerHost);
    t.trackerHosts = normalizedHosts;
    if (!t.trackerHost) t.trackerHost = t.trackerHosts[0] ?? '';
    return t;
  }
}

/** 多 key 兼容取值工具（对应 _pick） */
export class ModelsSafe {
  /** 从多个候选 key 中取第一个非空字符串 */
  static str(json: Record<string, Object>, keys: string[]): string {
    for (const k of keys) {
      const v = json[k];
      if (v !== null && v !== undefined) {
        return String(v);
      }
    }
    return '';
  }

  /** 从多个候选 key 中取第一个非空数字 */
  static number(json: Record<string, Object>, keys: string[]): number {
    for (const k of keys) {
      const v = json[k];
      if (typeof v === 'number') {
        return v;
      }
      if (typeof v === 'string') {
        const n = parseFloat(v);
        if (!Number.isNaN(n)) {
          return n;
        }
      }
    }
    return 0;
  }

  static bool(json: Record<string, Object>, keys: string[]): boolean {
    for (const k of keys) {
      const v = json[k];
      if (typeof v === 'boolean') {
        return v;
      }
      if (typeof v === 'string') {
        return ['1', 'true', 'yes', 'on'].includes(v.trim().toLowerCase());
      }
      if (typeof v === 'number') {
        return v !== 0;
      }
    }
    return false;
  }

  static strList(json: Record<string, Object>, keys: string[]): string[] {
    for (const k of keys) {
      const v = json[k];
      if (Array.isArray(v)) {
        return (v as Array<Object>).map(e => String(e));
      }
      if (typeof v === 'string' && v.length > 0) {
        return v.split(',').map(s => s.trim()).filter(s => s.length > 0);
      }
    }
    return [];
  }
}
