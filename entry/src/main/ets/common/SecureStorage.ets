import { asset } from '@kit.AssetStoreKit';
import { util } from '@kit.ArkTS';
import { BusinessError } from '@kit.BasicServicesKit';

/** 系统凭据库，仅设备解锁后可用，不参与跨设备同步。 */
export class SecureStorage {
  static async write(alias: string, value: string): Promise<void> {
    const encoder = new util.TextEncoder();
    const attributes: asset.AssetMap = new Map();
    attributes.set(asset.Tag.ALIAS, encoder.encodeInto(alias));
    attributes.set(asset.Tag.SECRET, encoder.encodeInto(value));
    attributes.set(asset.Tag.ACCESSIBILITY, asset.Accessibility.DEVICE_UNLOCKED);
    attributes.set(asset.Tag.SYNC_TYPE, asset.SyncType.NEVER);
    attributes.set(asset.Tag.CONFLICT_RESOLUTION, asset.ConflictResolution.OVERWRITE);
    await asset.add(attributes);
  }

  static async read(alias: string): Promise<string> {
    const query: asset.AssetMap = new Map();
    query.set(asset.Tag.ALIAS, new util.TextEncoder().encodeInto(alias));
    query.set(asset.Tag.RETURN_TYPE, asset.ReturnType.ALL);
    try {
      const rows = await asset.query(query);
      const value = rows[0]?.get(asset.Tag.SECRET);
      return value instanceof Uint8Array ? util.TextDecoder.create('utf-8').decodeToString(value) : '';
    } catch (e) {
      if ((e as BusinessError).code === asset.ErrorCode.NOT_FOUND) return '';
      throw new Error('系统凭据库暂不可用');
    }
  }

  static async remove(alias: string): Promise<void> {
    const query: asset.AssetMap = new Map();
    query.set(asset.Tag.ALIAS, new util.TextEncoder().encodeInto(alias));
    try {
      await asset.remove(query);
    } catch (e) {
      if ((e as BusinessError).code !== asset.ErrorCode.NOT_FOUND) throw new Error('未能移除系统凭据');
    }
  }

  static newHistoryAlias(): string {
    return 'history:' + util.generateRandomUUID();
  }
}
