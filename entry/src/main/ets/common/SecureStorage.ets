import { util } from '@kit.ArkTS';
import { CrossPlatform } from './CrossPlatform';
import { Prefs, StorageKeys } from './Prefs';

export class SecureStorage {
  private static readonly fallbackPrefix = 'secure_fallback:';
  private static fallbackKeyCache: string = '';

  private static async fallbackKey(): Promise<string> {
    if (SecureStorage.fallbackKeyCache) return SecureStorage.fallbackKeyCache;
    const saved = await Prefs.getGlobalString(StorageKeys.secureFallbackKey);
    if (saved) {
      SecureStorage.fallbackKeyCache = saved;
      return saved;
    }
    const generated = util.generateRandomUUID() + util.generateRandomUUID();
    await Prefs.setGlobalString(StorageKeys.secureFallbackKey, generated);
    SecureStorage.fallbackKeyCache = generated;
    return generated;
  }

  private static encode(value: string, key: string): string {
    const valueBytes = new util.TextEncoder().encodeInto(value);
    const keyBytes = new util.TextEncoder().encodeInto(key);
    const encoded = new Uint8Array(valueBytes.length);
    for (let i = 0; i < valueBytes.length; i++) {
      encoded[i] = valueBytes[i] ^ keyBytes[i % keyBytes.length];
    }
    return new util.Base64Helper().encodeToStringSync(encoded);
  }

  private static decode(value: string, key: string): string {
    const encoded = new util.Base64Helper().decodeSync(value);
    const keyBytes = new util.TextEncoder().encodeInto(key);
    const decoded = new Uint8Array(encoded.length);
    for (let i = 0; i < encoded.length; i++) {
      decoded[i] = encoded[i] ^ keyBytes[i % keyBytes.length];
    }
    return util.TextDecoder.create('utf-8').decodeToString(decoded);
  }

  static async write(alias: string, value: string): Promise<void> {
    let nativeSaved = false;
    try {
      await CrossPlatform.secureWrite(alias, value);
      nativeSaved = (await CrossPlatform.secureRead(alias)) === value;
    } catch {}
    if (nativeSaved) {
      await Prefs.removeGlobal(SecureStorage.fallbackPrefix + alias).catch(() => {});
      return;
    }
    const key = await SecureStorage.fallbackKey();
    await Prefs.setGlobalString(SecureStorage.fallbackPrefix + alias, SecureStorage.encode(value, key));
  }

  static async read(alias: string): Promise<string> {
    try {
      const nativeValue = await CrossPlatform.secureRead(alias);
      if (nativeValue) return nativeValue;
    } catch {}
    const encoded = await Prefs.getGlobalString(SecureStorage.fallbackPrefix + alias);
    if (!encoded) return '';
    try {
      return SecureStorage.decode(encoded, await SecureStorage.fallbackKey());
    } catch {
      return '';
    }
  }

  static async remove(alias: string): Promise<void> {
    try {
      await CrossPlatform.secureRemove(alias);
    } catch {}
    await Prefs.removeGlobal(SecureStorage.fallbackPrefix + alias);
  }

  static newHistoryAlias(): string {
    return 'history:' + util.generateRandomUUID();
  }
}
