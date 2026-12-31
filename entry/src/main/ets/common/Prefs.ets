import { preferences } from '@kit.ArkData';
import { Logger } from './Logger';

/**
 * 本地键值存储，基于 preferences，对应 core/storage/hive_manager.dart。
 * 按服务器+用户名划分命名空间（scope），隔离不同账号数据。
 */
export class Prefs {
  private static context: Context | null = null;
  private static scope: string = '';

  static async init(context: Context): Promise<void> {
    Prefs.context = context;
  }

  static setScope(server: string, username: string): void {
    Prefs.scope = `${encodeURIComponent(server).replace(/_/g, '%5F')}_${encodeURIComponent(username).replace(/_/g, '%5F')}`;
  }

  static clearScope(): void {
    Prefs.scope = '';
  }

  private static async store(): Promise<preferences.Preferences> {
    if (!Prefs.scope) throw new Error('账号未登录');
    return preferences.getPreferences(Prefs.context!, `harvest_${Prefs.scope}`);
  }

  /** 全局命名空间存储：跨账号共享、登录前可读写（认证态、登录历史、主题等） */
  private static async globalStore(): Promise<preferences.Preferences> {
    return preferences.getPreferences(Prefs.context!, 'harvest_global');
  }

  static async getGlobalString(key: string): Promise<string> {
    const store = await Prefs.globalStore();
    return (await store.get(key, '')) as string;
  }

  static async setGlobalString(key: string, value: string): Promise<void> {
    const store = await Prefs.globalStore();
    await store.put(key, value);
    await store.flush();
  }

  static async removeGlobal(key: string): Promise<void> {
    const store = await Prefs.globalStore();
    await store.delete(key);
    await store.flush();
  }

  static async setGlobalJson(key: string, value: object): Promise<void> {
    await Prefs.setGlobalString(key, JSON.stringify(value));
  }

  static async getGlobalJson<T>(key: string): Promise<T | null> {
    const raw = await Prefs.getGlobalString(key);
    if (raw.length === 0) {
      return null;
    }
    try {
      return JSON.parse(raw) as T;
    } catch (e) {
      Logger.error(`解析全局 ${key} 失败:`);
      return null;
    }
  }

  static async getString(key: string): Promise<string> {
    if (!Prefs.scope) return '';
    const store = await Prefs.store();
    return (await store.get(key, '')) as string;
  }

  static async setString(key: string, value: string): Promise<void> {
    const store = await Prefs.store();
    await store.put(key, value);
    await store.flush();
  }

  static async remove(key: string): Promise<void> {
    const store = await Prefs.store();
    await store.delete(key);
    await store.flush();
  }

  static async setJson(key: string, value: object): Promise<void> {
    await Prefs.setString(key, JSON.stringify(value));
  }

  static async getJson<T>(key: string): Promise<T | null> {
    const raw = await Prefs.getString(key);
    if (raw.length === 0) {
      return null;
    }
    try {
      return JSON.parse(raw) as T;
    } catch (e) {
      Logger.error(`解析 ${key} 失败:`);
      return null;
    }
  }
}

/** 存储键名，对应 core/storage/storage_keys.dart */
export class StorageKeys {
  static readonly accessToken = 'access_token';
  static readonly refreshToken = 'refresh_token';
  static readonly authState = 'auth_state';
  static readonly loginHistory = 'login_history';
  static readonly themeState = 'theme_state';
  static readonly searchHistory = 'search_history';
  static readonly searchSettings = 'search_settings';
  static readonly secureFallbackKey = 'secure_fallback_key';
}
