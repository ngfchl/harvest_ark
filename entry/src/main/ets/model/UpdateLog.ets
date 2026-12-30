type JsonMap = Record<string, Object>;

function first(row: JsonMap, keys: string[]): Object | undefined {
  for (const key of keys) {
    const v = row[key];
    if (v !== undefined && v !== null && String(v).trim()) return v;
  }
  return undefined;
}

function field(row: JsonMap, keys: string[]): string {
  return String(first(row, keys) ?? '').trim();
}

const HASH_KEYS: string[] = ['hash', 'hex', 'commit', 'commit_id', 'sha', 'id', 'revision'];
const MESSAGE_KEYS: string[] = ['message', 'msg', 'subject', 'title', 'summary', 'name', 'data', 'raw', 'text', 'line'];
const LATEST: RegExp = /up[ -]to[ -]date|no updates?|暂无更新|无更新|已是最新|已经是最新/i;

function sameRevision(left: string, right: string): boolean {
  const a = left.trim().toLowerCase().replace(/^refs\/tags\//, '').replace(/^v/, '');
  const b = right.trim().toLowerCase().replace(/^refs\/tags\//, '').replace(/^v/, '');
  if (!a || !b) return false;
  if (a === b) return true;
  return /^[0-9a-f]{7,40}$/.test(a) && /^[0-9a-f]{7,40}$/.test(b) &&
    (a.startsWith(b) || b.startsWith(a));
}


export class UpdateCommit {
  hash: string = '';
  message: string = '';
  date: string = '';
  author: string = '';

  constructor(raw: Object) {
    if (typeof raw === 'string') {
      const text = raw.trim();
      this.hash = text.match(/\b[0-9a-f]{7,40}\b/i)?.[0] ?? '';
      this.message = text.replace(this.hash, '').trim().replace(/^-\s*/, '') || text;
    } else if (raw && typeof raw === 'object') {
      const row = raw as JsonMap;
      this.hash = field(row, HASH_KEYS);
      this.message = field(row, MESSAGE_KEYS) || this.hash;
      this.date = field(row, ['date', 'time', 'datetime', 'created_at', 'commit_time', 'timestamp']);
      this.author = field(row, ['author', 'committer', 'user', 'username']);
    }
  }

  static list(raw: Object | undefined): UpdateCommit[] {
    if (!raw) return [];
    let rows: Object[] = [];
    if (Array.isArray(raw)) {
      rows = raw as Object[];
    } else if (typeof raw === 'string') {
      if (/^commit\s+[a-f0-9]{7,40}/im.test(raw)) {
        const result: UpdateCommit[] = [];
        for (const block of raw.split(/^commit\s+/im).slice(1)) {
          const lines = block.split('\n').map(line => line.trim()).filter(line => !!line);
          const entry = new UpdateCommit(lines.shift() ?? '');
          entry.author = lines.find(line => line.startsWith('Author:'))?.substring(7).trim() ?? '';
          entry.date = lines.find(line => line.startsWith('Date:'))?.substring(5).trim() ?? '';
          entry.message = lines.find(line => !/^(Author|Date):/.test(line)) ?? entry.hash;
          result.push(entry);
        }
        return result;
      }
      rows = raw.split('\n');
    } else if (typeof raw === 'object') {
      const map = raw as JsonMap;
      rows = first(map, HASH_KEYS.concat(MESSAGE_KEYS)) ? [raw] : Object.values(map);
    }
    return rows.map(row => new UpdateCommit(row)).filter(item => !!item.message && (!!item.hash || !LATEST.test(item.message)));
  }
}

export class UpdateLog {
  branch: string = '';
  local: string = '';
  remote: string = '';
  message: string = '';
  entries: UpdateCommit[] = [];
  current: number = -1;
  pending: number = 0;
  needsUpdate: boolean = false;
  known: boolean = false;
  error: string = '';

  static parse(data?: Object): UpdateLog {
    const log = new UpdateLog();
    if (data === undefined || data === null) return log;
    const row: JsonMap = typeof data === 'object' && !Array.isArray(data) ? data as JsonMap : {};
    const localCommit = new UpdateCommit(first(row, ['local_logs', 'localLog', 'local_log']) ?? '');
    log.branch = field(row, ['branch', 'current_branch']);
    log.local = field(row, ['local', 'local_version', 'localVersion', 'current', 'current_version']) || localCommit.hash;
    log.remote = field(row, ['remote', 'remote_version', 'remoteVersion', 'latest', 'latest_version']);
    log.message = field(row, ['message', 'msg', 'detail', 'summary', 'status']);
    const rawText = typeof data === 'string' ? data : field(row, ['raw', 'text', 'log_text', 'output', 'stdout', 'result']);
    const list = Array.isArray(data) ? data : first(row,
      ['update_notes', 'updateNotes', 'logs', 'log', 'commits', 'commit_logs', 'updates', 'changes', 'items', 'results']);
    log.entries = UpdateCommit.list(list);
    if (!log.entries.length) log.entries = UpdateCommit.list(rawText);
    if (!log.message && !log.entries.length) log.message = rawText;
    const flag = field(row, ['has_update', 'hasUpdate', 'need_update', 'needUpdate', 'can_update', 'canUpdate',
      'update', 'updated']).toLowerCase();
    const yes = ['1', 'yes', 'y', 'true'].includes(flag);
    const no = ['0', 'no', 'n', 'false'].includes(flag);
    const behind = Number(first(row, ['behind', 'behind_count', 'behindCount', 'count', 'total']));
    const hasCount = Number.isFinite(behind) && behind >= 0;
    if (log.local) log.current = log.entries.findIndex(entry => sameRevision(entry.hash, log.local));
    // 先计算远端更新数量，再补充可能未进入远端版本列表的本地记录。
    const remoteCount = log.entries.length;
    log.pending = no ? 0 : log.current >= 0 ? log.current : hasCount ? Math.trunc(behind) : remoteCount;
    log.needsUpdate = log.pending > 0 || (yes && !remoteCount && !hasCount);
    log.known = yes || no || hasCount || remoteCount > 0 || Array.isArray(data) || LATEST.test(log.message);
    if (log.local && log.current < 0) {
      localCommit.hash = localCommit.hash || log.local;
      log.current = log.entries.length;
      log.entries.push(localCommit);
    }
    return log;
  }

  status(): string {
    if (this.error) return '检查失败';
    if (this.needsUpdate) return this.pending ? `发现 ${this.pending} 个更新` : '发现更新';
    return this.known ? '已是最新' : '状态未知';
  }
}

export function commandMessage(data?: Object): string {
  const fallback = '已提交更新命令，请稍后重新检查';
  if (!data) return fallback;
  if (typeof data === 'string') return data.trim() || fallback;
  return field(data as JsonMap, ['message', 'msg', 'detail', 'summary', 'output', 'stdout', 'result']) || fallback;
}
