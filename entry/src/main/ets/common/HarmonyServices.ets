import { common } from '@kit.AbilityKit';
import { util } from '@kit.ArkTS';

interface AssetModule {
  add(attributes: Object): Promise<void>;
  query(query: Object): Promise<Array<Map<Object, Object>>>;
  remove(query: Object): Promise<void>;
}

/** HarmonyOS 原生能力回退，运行时调用以兼容 ArkUI-X 编译。 */
export class HarmonyServices {
  private static context: common.UIAbilityContext | null = null;
  private static assetUnavailable: boolean = false;

  static init(context: Object): void {
    HarmonyServices.context = context as common.UIAbilityContext;
  }

  private static async assetKit(): Promise<Record<string, Object>> {
    if (HarmonyServices.assetUnavailable) throw new Error('AssetStoreKit 不可用');
    const kit = await import('@kit.AssetStoreKit') as Record<string, Object>;
    const asset = kit['asset'];
    if (!asset) {
      HarmonyServices.assetUnavailable = true;
      throw new Error('AssetStoreKit 不可用');
    }
    return asset as Record<string, Object>;
  }

  static async secureWrite(alias: string, value: string): Promise<void> {
    const asset = await HarmonyServices.assetKit();
    const tag = asset['Tag'] as Record<string, Object>;
    const accessibility = asset['Accessibility'] as Record<string, Object>;
    const syncType = asset['SyncType'] as Record<string, Object>;
    const conflict = asset['ConflictResolution'] as Record<string, Object>;
    const encoder = new util.TextEncoder();
    const attributes: Map<Object, Object> = new Map();
    attributes.set(tag['ALIAS'], encoder.encodeInto(alias));
    attributes.set(tag['SECRET'], encoder.encodeInto(value));
    attributes.set(tag['ACCESSIBILITY'], accessibility['DEVICE_UNLOCKED']);
    attributes.set(tag['SYNC_TYPE'], syncType['NEVER']);
    attributes.set(tag['CONFLICT_RESOLUTION'], conflict['OVERWRITE']);
    const module = asset as Object as AssetModule;
    await module.add(attributes);
  }

  static async secureRead(alias: string): Promise<string> {
    const asset = await HarmonyServices.assetKit();
    const tag = asset['Tag'] as Record<string, Object>;
    const returnType = asset['ReturnType'] as Record<string, Object>;
    const query: Map<Object, Object> = new Map();
    query.set(tag['ALIAS'], new util.TextEncoder().encodeInto(alias));
    query.set(tag['RETURN_TYPE'], returnType['ALL']);
    try {
      const module = asset as Object as AssetModule;
      const rows = await module.query(query);
      const value = rows[0]?.get(tag['SECRET']);
      return value instanceof Uint8Array ? util.TextDecoder.create('utf-8').decodeToString(value) : '';
    } catch {
      return '';
    }
  }

  static async secureRemove(alias: string): Promise<void> {
    const asset = await HarmonyServices.assetKit();
    const tag = asset['Tag'] as Record<string, Object>;
    const query: Map<Object, Object> = new Map();
    query.set(tag['ALIAS'], new util.TextEncoder().encodeInto(alias));
    try {
      const module = asset as Object as AssetModule;
      await module.remove(query);
    } catch {}
  }

  static async openUrl(url: string): Promise<void> {
    const context = HarmonyServices.context;
    if (!context) throw new Error('窗口尚未初始化');
    const record = context as Object as Record<string, Object>;
    const openLink = record['openLink'] as (address: string, options: Record<string, Object>) => Promise<void>;
    if (typeof openLink !== 'function') throw new Error('当前系统无法打开链接');
    throw new Error('当前系统无法打开链接');
  }
}
