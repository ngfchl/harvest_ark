import { Http } from './Http';
import { API } from './Api';
import { Logger } from './Logger';
import { Downloader, DownloaderSpeedData } from '../model/Models';

/**
 * 启动预加载服务：APP 启动时一次性拉取下载器全量数据并缓存，
 * 下载页打开时直接读缓存实现秒开，无需等待网络。
 * 对应 Flutter 端启动时预取各模块数据的思路。
 */
export class PreloadService {
  private static cachedDownloaders: Downloader[] = [];
  private static cachedSpeeds: Map<string, DownloaderSpeedData> = new Map();
  private static hasData: boolean = false;
  private static preloading: boolean = false;
  private static revision: number = 0;

  /** 是否已有缓存数据（下载页据此决定是否显示 Loading） */
  static get ready(): boolean {
    return PreloadService.hasData;
  }

  /** 获取缓存的下载器列表（副本，避免外部修改） */
  static getDownloaders(): Downloader[] {
    return PreloadService.cachedDownloaders.slice();
  }

  /** 获取缓存的速度数据（副本） */
  static getSpeeds(): Map<string, DownloaderSpeedData> {
    return new Map(PreloadService.cachedSpeeds);
  }

  /** 更新缓存的速度数据（WS 帧到达时调用，保持缓存最新） */
  static updateSpeed(downloaderId: string, data: DownloaderSpeedData): void {
    PreloadService.cachedSpeeds.set(downloaderId, data);
  }

  /** 更新缓存的下载器列表（下拉刷新时调用） */
  static updateDownloaders(list: Downloader[]): void {
    PreloadService.revision++;
    PreloadService.preloading = false;
    PreloadService.cachedDownloaders = list.slice();
    PreloadService.hasData = true;
  }

  /**
   * 启动预加载：拉取下载器全量列表。
   * 在 Index.init 登录态恢复后调用，失败静默（下载页会自行重试）。
   */
  static async preloadDownloaders(): Promise<void> {
    if (PreloadService.preloading) {
      return;
    }
    PreloadService.preloading = true;
    const revision = PreloadService.revision;
    try {
      const raw = await Http.get<Object>(API.DOWNLOADER_LIST);
      if (revision === PreloadService.revision && Array.isArray(raw)) {
        PreloadService.cachedDownloaders = (raw as Array<Record<string, Object>>).map(Downloader.fromJson);
        PreloadService.hasData = true;
        Logger.info(`[Preload] 下载器预加载完成: ${PreloadService.cachedDownloaders.length} 个`);
      }
    } catch (e) {
      Logger.warn(`[Preload] 下载器预加载失败: ${JSON.stringify(e)}`);
    } finally {
      if (revision === PreloadService.revision) {
        PreloadService.preloading = false;
      }
    }
  }

  /** 清空缓存（退出登录时调用） */
  static clear(): void {
    PreloadService.revision++;
    PreloadService.preloading = false;
    PreloadService.cachedDownloaders = [];
    PreloadService.cachedSpeeds = new Map();
    PreloadService.hasData = false;
  }
}
