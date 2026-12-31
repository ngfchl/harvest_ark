import { ModelsSafe, Torrent } from './Models';

type JsonMap = Record<string, Object>;

export class TorrentSnapshot {
  private rows: Map<string, JsonMap> = new Map();
  private parsed: Map<string, Torrent> = new Map();
  private ids: Map<number, string> = new Map();

  // Qb 的 torrents 以哈希为键，Tr 则用数组。必须区分空的全量快照与仅包含速度的增量帧。
  merge(data: JsonMap, initial: boolean = false): Torrent[] {
    if (!data || typeof data !== 'object' || Array.isArray(data)) throw new Error('无效的下载器响应');
    const raw = data['torrents'];
    if (raw !== undefined && raw !== null && typeof raw !== 'object') throw new Error('种子数据格式异常');
    const entries: JsonMap = raw && typeof raw === 'object' ? raw as JsonMap : {};
    const keys = Object.keys(entries);
    const list = Array.isArray(raw);
    const status = (data['status'] ?? data['server_state']) as JsonMap | undefined;
    const count = Number(status?.['torrentCount'] ?? status?.['torrent_count'] ?? status?.['torrents_num'] ?? -1);
    const full = initial || data['full_update'] === true ||
      (data['full_update'] !== false && list && count >= 0 && keys.length === count);
    if (full) {
      this.rows.clear();
      this.parsed.clear();
      this.ids.clear();
    }

    for (const key of keys) {
      const value = entries[key];
      if (!value || typeof value !== 'object' || Array.isArray(value)) continue;
      const row = value as JsonMap;
      const keyedHash = !list && /^[0-9a-f]{32,64}$/i.test(key) ? key : '';
      const hash = keyedHash || ModelsSafe.str(row, ['hashString', 'hash_string', 'hash']) ||
        ModelsSafe.str(row, ['infohash_v1']) || ModelsSafe.str(row, ['infohash_v2', 'infoHash', 'info_hash', 'torrent_hash']);
      const id = Number(row['id'] ?? (!list && /^\d{1,12}$/.test(key) ? key : 0));
      const oldKey = id ? this.ids.get(id) : undefined;
      const identity = hash.toLowerCase() || oldKey || (id > 0 ? `id:${id}` : '');
      if (!identity) continue;
      const previous = this.rows.get(identity) ?? (id ? this.rows.get(`id:${id}`) : undefined);
      if (oldKey && oldKey !== identity) {
        this.rows.delete(oldKey);
        this.parsed.delete(oldKey);
      }
      // 不保留完整 tracker_stats 历史，防止大库持续占用内存。
      const merged: JsonMap = previous ?? {};
      if (merged['id'] && id > 0 && Number(merged['id']) !== id) this.ids.delete(Number(merged['id']));
      for (const field of Object.keys(row)) {
        if (field === 'tracker_stats' || field === 'trackerStats' || field === 'trackers') {
          const trackers = row[field] as JsonMap[];
          const hosts: string[] = [];
          if (Array.isArray(trackers)) {
            for (const tr of trackers) {
              if (!tr) continue;
              const host = ModelsSafe.str(tr, ['host', 'announce', 'url', 'sitename'])
                .replace(/^\w+:\/\//, '').split(/[/?#]/)[0].split('@').pop();
              if (host && !hosts.includes(host)) hosts.push(host);
            }
          }
          merged['trackerHosts'] = hosts;
          const first = Array.isArray(trackers) ? trackers[0] : undefined;
          merged['tracker'] = first ? ModelsSafe.str(first, ['announce', 'url', 'host']) : '';
        } else if (field !== 'comment' && field !== 'torrent_file' && field !== 'torrentFile' &&
          field !== 'files' && field !== 'fileStats' && field !== 'file_stats' && field !== 'peers') {
          merged[field] = row[field];
        }
      }
      if (hash) merged['hashString'] = hash;
      if (id > 0) {
        merged['id'] = id;
        this.ids.set(id, identity);
      }
      this.rows.set(identity, merged);
      this.parsed.set(identity, Torrent.fromJson(merged));
    }
    for (const key of ModelsSafe.strList(data, ['torrents_removed', 'removed'])) {
      const identity = /^\d{1,12}$/.test(key) ? this.ids.get(Number(key)) ?? 'id:' + key : key.toLowerCase();
      const id = this.rows.get(identity)?.['id'];
      if (id) this.ids.delete(Number(id));
      this.rows.delete(identity);
      this.parsed.delete(identity);
    }
    return Array.from(this.parsed.values());
  }

  static targets(hashes: string[], transmission: boolean): string[] {
    const targets = Array.from(new Set<string>(hashes.map(hash => hash.trim().toLowerCase())));
    if (!targets.length || targets.some(hash => !/^(?:[0-9a-f]{40}|[0-9a-f]{64})$/.test(hash) &&
      !(transmission && /^[1-9]\d{0,9}$/.test(hash)))) {
      throw new Error('种子标识缺失或无效，请刷新后重试');
    }
    return targets;
  }

  static command(action: string, hashes: string[], transmission: boolean, deleteFiles: boolean = false): JsonMap {
    const targets = TorrentSnapshot.targets(hashes, transmission);
    const tr: Record<string, string> = {
      'resume': 'start_torrent', 'pause': 'stop_torrent', 'recheck': 'verify_torrent',
      'reannounce': 'reannounce_torrent', 'delete': 'remove_torrent', 'top_priority': 'queue_top',
      'bottom_priority': 'queue_bottom', 'increase_priority': 'queue_up', 'decrease_priority': 'queue_down'
    };
    const qb: Record<string, string> = {
      'top_priority': 'topPrio', 'bottom_priority': 'bottomPrio',
      'increase_priority': 'increasePrio', 'decrease_priority': 'decreasePrio'
    };
    if (!Object.keys(tr).includes(action)) throw new Error('不支持的操作');
    const body: JsonMap = { 'command': transmission ? tr[action] : qb[action] ?? action };
    body[transmission ? 'ids' : 'torrent_hashes'] = targets;
    if (action === 'delete') body[transmission ? 'delete_data' : 'delete_files'] = deleteFiles;
    return body;
  }
}

// 每次离开页面或更换下载器都建立新一代快照，迟到的 HTTP 全量不能覆盖已收到的推送。
export class TorrentFeed {
  private snapshot: TorrentSnapshot = new TorrentSnapshot();
  private serial: number = 0;
  private frameAt: number = 0;
  private requestAt: number = 0;
  rows: Torrent[] = [];
  ready: boolean = false;
  private pending: JsonMap[] = [];

  reset(): void {
    this.snapshot = new TorrentSnapshot();
    this.serial++;
    this.frameAt = 0;
    this.requestAt = 0;
    this.rows = [];
    this.ready = false;
    this.pending = [];
  }

  begin(now: number): number {
    this.requestAt = now;
    return ++this.serial;
  }

  current(serial: number): boolean { return serial === this.serial; }

  accept(data: JsonMap, now: number, serial: number = 0): boolean {
    if (serial && !this.current(serial)) return false;
    // Go 的 Tr WS 始终发送全量数组。显式声明 full_update=false 的旧服务允许增量。
    const full = !!serial || (Array.isArray(data?.['torrents']) && data?.['full_update'] !== false &&
      !data?.['removed'] && !data?.['torrents_removed']);
    // 首个增量并不能建立基线。保留请求中的全量，按顺序补放期间的变化。
    if (!this.ready && !full && data?.['full_update'] !== true) {
      if (this.pending.length === 8) this.pending.shift();
      this.pending.push(data);
      return false;
    }
    if (!full && data['full_update'] !== true && !data['torrents'] && !data['removed'] &&
      !data['torrents_removed']) return false;
    this.rows = this.snapshot.merge(data, full);
    if (serial) {
      for (const delta of this.pending) this.rows = this.snapshot.merge(delta);
    }
    this.pending = [];
    this.ready = true;
    if (!serial) {
      this.serial++;
      this.frameAt = now;
    }
    return true;
  }

  live(now: number): boolean {
    return this.frameAt > 0 && now - this.frameAt < 16000;
  }

  polling(now: number): boolean {
    return now - this.frameAt >= 16000 && now - this.requestAt >= 16000;
  }
}
