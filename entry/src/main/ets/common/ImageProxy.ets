/**
 * 图片 URL 处理工具：TMDB/豆瓣海报加速代理。
 * 对应 Flutter 端 core/utils/fetch_faster_github_proxy.dart 的代理探测思路，
 * 这里简化为可配置的代理前缀转换。
 */
export class ImageProxy {
  // TMDB 图片基础 URL
  private static readonly TMDB_IMAGE_BASE = 'https://image.tmdb.org/t/p/';
  private static readonly TMDB_DEFAULT_SIZE = 'w342';

  private static proxyPrefix: string = '';

  /** 设置自定义代理前缀 */
  static setProxy(prefix: string): void {
    ImageProxy.proxyPrefix = prefix.trim();
  }

  /** 获取当前代理前缀 */
  static getProxy(): string {
    return ImageProxy.proxyPrefix;
  }

  /**
   * 拼接 TMDB 图片完整 URL。
   * @param path TMDB 相对路径，如 '/abc123.jpg'
   * @param size 图片尺寸，默认 w342
   */
  static tmdbImageUrl(path: string, size: string = ImageProxy.TMDB_DEFAULT_SIZE): string {
    if (path.length === 0) {
      return '';
    }
    // 已是完整 URL 直接返回
    if (path.startsWith('http://') || path.startsWith('https://')) {
      return ImageProxy.applyProxy(path);
    }
    const url = `${ImageProxy.TMDB_IMAGE_BASE}${size}/${path.replace(/^\/+/, '')}`;
    return ImageProxy.applyProxy(url);
  }

  /**
   * 处理任意图片 URL：应用代理前缀。
   * 支持替换域名或添加前缀两种模式。
   */
  static applyProxy(url: string): string {
    if (url.length === 0 || ImageProxy.proxyPrefix.length === 0) {
      return url;
    }
    // 模式1：代理前缀直接拼接（如 https://proxy.example.com/https://image.tmdb.org/...）
    if (ImageProxy.proxyPrefix.endsWith('/')) {
      return `${ImageProxy.proxyPrefix}${url}`;
    }
    return `${ImageProxy.proxyPrefix}/${url}`;
  }

  /**
   * 处理豆瓣图片 URL：豆瓣图片通常有防盗链，需要 Referer 或代理。
   * 这里简化为域名替换代理。
   */
  static doubanImageUrl(url: string): string {
    if (url.length === 0) {
      return '';
    }
    return ImageProxy.applyProxy(url);
  }

  /** 重置初始化状态（配置变更时调用） */
  static reset(): void {
    ImageProxy.proxyPrefix = '';
  }
}
