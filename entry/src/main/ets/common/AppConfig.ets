import { preferences } from '@kit.ArkData';

/** 全局应用配置：服务器地址规范化 + 持久化，对应 core/config/app_config.dart */
export class AppConfig {
  private static serverKey = 'harvest_server_url';
  private static server: string = '';
  static async init(context: Context): Promise<void> {
    const store = await preferences.getPreferences(context, 'harvest_config');
    AppConfig.server = (await store.get(AppConfig.serverKey, '')) as string;
  }

  static get baseUrl(): string {
    return AppConfig.server;
  }

  // 图片代理配置
  private static imageProxyKey = 'harvest_image_proxy';
  private static imageProxy: string = '';

  static async loadImageProxy(context: Context): Promise<void> {
    const store = await preferences.getPreferences(context, 'harvest_config');
    AppConfig.imageProxy = (await store.get(AppConfig.imageProxyKey, '')) as string;
  }

  static getImageProxy(): string {
    return AppConfig.imageProxy;
  }

  static async setImageProxy(context: Context, prefix: string): Promise<void> {
    AppConfig.imageProxy = prefix.trim();
    const store = await preferences.getPreferences(context, 'harvest_config');
    await store.put(AppConfig.imageProxyKey, AppConfig.imageProxy);
    await store.flush();
  }

  /** 规范化：去尾部斜杠，缺省补 http:// */
  static normalizeBaseUrl(raw: string): string {
    let url = raw.trim().replace(/^https?:\/\//i, (scheme: string) => scheme.toLowerCase());
    if (url.length === 0) {
      return url;
    }
    if (!url.startsWith('http://') && !url.startsWith('https://')) {
      url = `http://${url}`;
    }
    while (url.endsWith('/')) {
      url = url.substring(0, url.length - 1);
    }
    return url;
  }

  static validBaseUrl(url: string): boolean {
    const match = /^https?:\/\/(?:\[[a-f0-9:]+\]|[^\s/:?#@\\]+)(?::(\d{1,5}))?(?:\/[^\s?#\\]*)?$/i.exec(url);
    return !!match && (!match[1] || (Number(match[1]) > 0 && Number(match[1]) <= 65535));
  }

  static async setBaseUrl(context: Context, raw: string): Promise<void> {
    AppConfig.server = AppConfig.normalizeBaseUrl(raw);
    const store = await preferences.getPreferences(context, 'harvest_config');
    await store.put(AppConfig.serverKey, AppConfig.server);
    await store.flush();
  }

  static apiUrl(path: string): string {
    if (path.startsWith('http://') || path.startsWith('https://')) {
      return path;
    }
    return `${AppConfig.server}${path}`;
  }
}
