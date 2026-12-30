import { ModelsSafe, Torrent } from './Models';

type JsonMap = Record<string, Object>;

export class TorrentSnapshot {
  private rows: Map<string, JsonMap> = new Map();
  private ids: Map<number, string> = new Map();

  // Qb 的 torrents 以哈希为键，Tr 则用数组。必须区分空的全量快照与仅包含速度的增量帧。
  merge(data: JsonMap, initial: boolean = false): Torrent[] {
    const raw = data['torrents'];
    const entries = raw && typeof raw === 'object' ? raw as JsonMap : {};
    const keys = Object.keys(entries);
    const list = Array.isArray(raw);
    const status = (data['status'] ?? data['server_state']) as JsonMap | undefined;
    const count = Number(status?.['torrentCount'] ?? status?.['torrent_count'] ?? status?.['torrents_num'] ?? -1);
    const full = initial || data['full_update'] === true ||
      (data['full_update'] !== false && list && count >= 0 && keys.length === count);
    if (full) {
      this.rows.clear();
      this.ids.clear();
    }

    for (const key of keys) {
      const value = entries[key];
      if (!value || typeof value !== 'object' || Array.isArray(value)) continue;
      const row = value as JsonMap;
      const keyedHash = !list && /^[0-9a-f]{32,64}$/i.test(key) ? key : '';
      const hash = keyedHash || ModelsSafe.str(row, ['hashString', 'hash_string', 'hash', 'infohash_v1',
        'infohash_v2', 'infoHash', 'info_hash', 'torrent_hash']);
      const id = Number(row['id'] ?? (!list && /^\d{1,12}$/.test(key) ? key : 0));
      const oldKey = id ? this.ids.get(id) : undefined;
      const identity = hash.toLowerCase() || oldKey || (id > 0 ? `id:${id}` : '');
      if (!identity) continue;
      const previous = this.rows.get(identity) ?? (id ? this.rows.get(`id:${id}`) : undefined);
      if (oldKey && oldKey !== identity) this.rows.delete(oldKey);
      // 不保留完整 tracker_stats 历史，防止大库持续占用内存。
      const merged: JsonMap = previous ?? {};
      for (const field of Object.keys(row)) {
        if (field === 'tracker_stats' || field === 'trackerStats' || field === 'trackers') {
          const trackers = row[field] as JsonMap[];
          const first = Array.isArray(trackers) ? trackers[0] : undefined;
          merged['tracker'] = first ? ModelsSafe.str(first, ['announce', 'url', 'host']) : '';
        } else if (field !== 'comment' && field !== 'torrent_file') {
          merged[field] = row[field];
        }
      }
      if (hash) merged['hashString'] = hash;
      if (id > 0) {
        merged['id'] = id;
        this.ids.set(id, identity);
      }
      this.rows.set(identity, merged);
    }
    for (const key of ModelsSafe.strList(data, ['torrents_removed', 'removed'])) {
      const identity = this.ids.get(Number(key)) ?? key.toLowerCase();
      const id = this.rows.get(identity)?.['id'];
      if (id) this.ids.delete(Number(id));
      this.rows.delete(identity);
    }
    return Array.from(this.rows.values()).map(Torrent.fromJson);
  }

  static command(action: string, hashes: string[], transmission: boolean): JsonMap {
    if (!hashes.length || hashes.some(hash => !hash.trim())) {
      throw new Error('缺少种子标识');
    }
    const commands: Record<string, string> = {
      'resume': 'start_torrent', 'pause': 'stop_torrent', 'recheck': 'verify_torrent',
      'reannounce': 'reannounce_torrent', 'delete': 'remove_torrent', 'top_priority': 'queue_top',
      'bottom_priority': 'queue_bottom', 'increase_priority': 'queue_up', 'decrease_priority': 'queue_down'
    };
    if (!commands[action]) {
      throw new Error('不支持的操作');
    }
    const body: JsonMap = { 'command': transmission ? commands[action] : action };
    body[transmission ? 'ids' : 'torrent_hashes'] = hashes;
    if (action === 'delete') {
      body[transmission ? 'delete_data' : 'delete_files'] = false;
    }
    return body;
  }
}
