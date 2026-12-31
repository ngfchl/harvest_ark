import { util } from '@kit.ArkTS';
import { CrossPlatform } from './CrossPlatform';

export class SecureStorage {
  static async write(alias: string, value: string): Promise<void> {
    await CrossPlatform.secureWrite(alias, value);
  }

  static async read(alias: string): Promise<string> {
    return CrossPlatform.secureRead(alias);
  }

  static async remove(alias: string): Promise<void> {
    await CrossPlatform.secureRemove(alias);
  }

  static newHistoryAlias(): string {
    return 'history:' + util.generateRandomUUID();
  }
}
