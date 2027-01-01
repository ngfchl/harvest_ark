import { ModelsSafe } from './Models';
import { redactLog } from './Redaction';

type JsonMap = Record<string, Object>;

function records(value: Object | undefined): JsonMap[] {
  return Array.isArray(value) ? (value as JsonMap[]).filter(v => !!v && typeof v === 'object') : [];
}

export class TorrentFile {
  path: string;
  size: number;
  progress: number;
  constructor(row: JsonMap, stats: JsonMap | undefined) {
    this.path = ModelsSafe.str(row, ['name', 'path', 'Name', 'Path']);
    this.size = ModelsSafe.number(row, ['size', 'length', 'Length', 'Size']);
    const bytes = ModelsSafe.number(row, ['bytesCompleted', 'bytes_completed', 'BytesCompleted', 'Completed']) ||
      (stats ? ModelsSafe.number(stats, ['bytesCompleted', 'bytes_completed', 'BytesCompleted', 'Completed']) : 0);
    const progress = row['progress'] !== undefined ? Number(row['progress']) : this.size > 0 ? bytes / this.size : 0;
    this.progress = Math.min(1, Math.max(0, progress || 0));
  }
}

export class TorrentTracker {
  address: string = '';
  host: string;
  status: string;
  message: string;
  constructor(row: JsonMap) {
    const url = ModelsSafe.str(row, ['url', 'announce', 'host']);
    this.address = ModelsSafe.str(row, ['url', 'announce']);
    this.host = url.replace(/^\w+:\/\//, '').split(/[/?#]/)[0].split('@').pop() || '未知 Tracker';
    this.message = redactLog(ModelsSafe.str(row, ['msg', 'lastAnnounceResult', 'last_announce_result'])
      .replace(/(?:https?|udp):\/\/\S+/gi, '[Tracker]'));
    if (row['status'] !== undefined) {
      this.status = ['停用', '未连接', '正常', '连接中', '错误'][Number(row['status'])] ?? '未知';
    } else if (ModelsSafe.bool(row, ['lastAnnounceTimedOut', 'last_announce_timed_out'])) this.status = '超时';
    else if (ModelsSafe.bool(row, ['lastAnnounceSucceeded', 'last_announce_succeeded'])) this.status = '正常';
    else if (ModelsSafe.bool(row, ['hasAnnounced', 'has_announced'])) this.status = '汇报失败';
    else this.status = ['未连接', '等待中', '排队中', '汇报中'][Number(row['announceState'] ?? row['announce_state'])] ?? '未知';
  }
}

export class TorrentDetail {
  files: TorrentFile[];
  trackers: TorrentTracker[];
  path: string;
  constructor(raw: JsonMap) {
    if (!raw || typeof raw !== 'object' || Array.isArray(raw)) throw new Error('未返回种子详情');
    const property = raw['properties'];
    const properties = property && typeof property === 'object' && !Array.isArray(property) ? property as JsonMap : raw;
    this.path = ModelsSafe.str(properties, ['save_path', 'savePath', 'downloadDir', 'download_dir']);
    const stats = records(raw['fileStats'] ?? raw['file_stats']);
    this.files = records(raw['files']).map((file, index) => new TorrentFile(file, stats[index]));
    const trackers = records(raw['trackerStats'] ?? raw['tracker_stats']);
    this.trackers = (trackers.length ? trackers : records(raw['trackers'])).map(row => new TorrentTracker(row));
  }
}
