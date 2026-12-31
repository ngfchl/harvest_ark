import { Downloader, DownloaderSpeedData } from './Models';

type JsonMap = Record<string, Object>;

export function downloaderFlag(item: Downloader, active: boolean): JsonMap {
  return active ? { 'is_active': !item.isActive } : { 'brush': item.participates };
}

export function downloaderSummary(list: Downloader[]): string {
  const enabled = list.filter(item => item.isActive).length;
  const repeat = list.filter(item => item.participates).length;
  return '全部 ' + list.length + '  ·  启用 ' + enabled + '  ·  辅种 ' + repeat;
}

// 状态接口每条消息只包含一台下载器，离线与超时不能清空其他下载器。
export class DownloaderStatus {
  private speeds: Map<string, DownloaderSpeedData> = new Map();
  private seen: Map<string, number> = new Map();

  update(list: Downloader[], frame: JsonMap, now: number): void {
    for (const key of Object.keys(frame)) {
      const raw = frame[key];
      const item = list.find(d => d.isActive && d.matchesWsKey(key));
      if (!item || !raw || typeof raw !== 'object' || Array.isArray(raw)) continue;
      this.speeds.set(item.id, DownloaderSpeedData.fromJson(item.id, raw as JsonMap));
      this.seen.set(item.id, now);
    }
  }

  snapshot(list: Downloader[], now: number): Map<string, DownloaderSpeedData> {
    this.seen.forEach((time: number, id: string) => {
      if (now - time >= 15000 || !list.some(item => item.id === id && item.isActive)) {
        this.seen.delete(id);
        this.speeds.delete(id);
      }
    });
    return new Map(this.speeds);
  }

  clear(): void {
    this.speeds.clear();
    this.seen.clear();
  }
}


export class DownloaderTotalSpeed {
  download: number = 0;
  upload: number = 0;
}

export function downloaderTotalSpeed(list: Downloader[], speeds: Map<string, DownloaderSpeedData>): DownloaderTotalSpeed {
  const total = new DownloaderTotalSpeed();
  for (const item of list) {
    const speed = speeds.get(item.id);
    if (!item.isActive || !speed?.online || !speed.available) continue;
    total.download += Math.max(0, speed.info.downloadSpeed);
    total.upload += Math.max(0, speed.info.uploadSpeed);
  }
  return total;
}
