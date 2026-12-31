import { http } from '@kit.NetworkKit';
import { image } from '@kit.ImageKit';

type JsonMap = Record<string, Object>;

/** 豆瓣图片需要独立的请求头，避免把 Harvest 的令牌或站点 Cookie 发送给图片服务器。 */
export class DoubanImageLoader {
  private static cache: Map<string, Promise<PixelMap | null>> = new Map();
  private static readonly USER_AGENT = 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/114.0.0.0 Safari/537.36';

  static load(url: string, cookie: string): Promise<PixelMap | null> {
    if (!url) return Promise.resolve(null);
    const key = JSON.stringify([url, cookie]);
    const cached = DoubanImageLoader.cache.get(key);
    if (cached) return cached;
    const task = DoubanImageLoader.request(url, cookie);
    DoubanImageLoader.cache.set(key, task);
    if (DoubanImageLoader.cache.size > 64) {
      const first = DoubanImageLoader.cache.keys().next().value as string;
      DoubanImageLoader.cache.delete(first);
    }
    return task;
  }

  private static async request(url: string, cookie: string): Promise<PixelMap | null> {
    const client = http.createHttp();
    try {
      const headers: JsonMap = {
        'Referer': 'https://movie.douban.com/',
        'User-Agent': DoubanImageLoader.USER_AGENT
      };
      if (cookie.trim()) headers['Cookie'] = cookie.trim();
      const response = await client.request(url, {
        method: http.RequestMethod.GET,
        header: headers,
        usingCache: false,
        expectDataType: http.HttpDataType.ARRAY_BUFFER,
        maxLimit: 10 * 1024 * 1024,
        connectTimeout: 10000,
        readTimeout: 20000
      });
      const body = response.result;
      if (response.responseCode !== 200 || !(body instanceof ArrayBuffer) || body.byteLength < 16) return null;
      const source = image.createImageSource(body);
      try {
        return await source.createPixelMap();
      } finally {
        source.release();
      }
    } catch {
      return null;
    } finally {
      client.destroy();
    }
  }
}
