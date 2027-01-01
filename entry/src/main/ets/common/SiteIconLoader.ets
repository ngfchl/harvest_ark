import { http } from '@kit.NetworkKit';
import { image } from '@kit.ImageKit';
import { Http } from './Http';

interface IconRequest {
  headers: Record<string, string>;
  method: http.RequestMethod;
  expectDataType: http.HttpDataType;
  maxLimit: number;
  connectTimeout: number;
  readTimeout: number;
}

export class SiteIconLoader {
  private static cache: Map<string, Promise<PixelMap | null>> = new Map();

  static load(address: string, authenticated: boolean): Promise<PixelMap | null> {
    const key = Http.sessionKey() + ':' + address;
    const cached = SiteIconLoader.cache.get(key);
    if (cached) return cached;
    const task = SiteIconLoader.request(address, authenticated);
    SiteIconLoader.cache.set(key, task);
    if (SiteIconLoader.cache.size > 128) {
      const first: string | undefined = SiteIconLoader.cache.keys().next().value;
      if (first !== undefined) SiteIconLoader.cache.delete(first);
    }
    return task;
  }

  static clear(): void { SiteIconLoader.cache.clear(); }

  private static async request(address: string, authenticated: boolean): Promise<PixelMap | null> {
    const client = http.createHttp();
    try {
      const options: IconRequest = {
        headers: authenticated ? Http.imageHeaders() : {},
        method: http.RequestMethod.GET,
        expectDataType: http.HttpDataType.ARRAY_BUFFER,
        maxLimit: 5 * 1024 * 1024,
        connectTimeout: 8000,
        readTimeout: 15000
      };
      const response = await client.request(address, options);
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
