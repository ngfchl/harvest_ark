import Bridge from '@arkui-x.bridge';
import { deviceInfo } from '@kit.BasicServicesKit';
import { HarmonyServices } from './HarmonyServices';

export class CrossPlatform {
  private static secure: Bridge.BridgeObject | null = null;
  private static platform: Bridge.BridgeObject | null = null;

  private static initBridges(): void {
    if (CrossPlatform.secure && CrossPlatform.platform) return;
    try {
      CrossPlatform.secure = Bridge.createBridge('harvest_secure');
      CrossPlatform.platform = Bridge.createBridge('harvest_platform');
    } catch {
      CrossPlatform.secure = null;
      CrossPlatform.platform = null;
    }
  }

  static hasNativeBridge(): boolean {
    CrossPlatform.initBridges();
    return CrossPlatform.secure !== null && CrossPlatform.platform !== null;
  }

  private static requireSecure(): Bridge.BridgeObject {
    CrossPlatform.initBridges();
    if (!CrossPlatform.secure) throw new Error('安全存储不可用');
    return CrossPlatform.secure;
  }

  private static requirePlatform(): Bridge.BridgeObject {
    CrossPlatform.initBridges();
    if (!CrossPlatform.platform) throw new Error('当前平台原生桥接不可用');
    return CrossPlatform.platform;
  }

  static async secureWrite(alias: string, value: string): Promise<void> {
    if (!CrossPlatform.hasNativeBridge()) return HarmonyServices.secureWrite(alias, value);
    const result = await CrossPlatform.requireSecure().callMethod('write', alias, value);
    if (result === 'error' || result === '') throw new Error('安全凭据写入失败');
  }

  static async secureRead(alias: string): Promise<string> {
    if (!CrossPlatform.hasNativeBridge()) return HarmonyServices.secureRead(alias);
    const value = await CrossPlatform.requireSecure().callMethod('read', alias);
    return typeof value === 'string' ? value : '';
  }

  static async secureRemove(alias: string): Promise<void> {
    if (!CrossPlatform.hasNativeBridge()) return HarmonyServices.secureRemove(alias);
    await CrossPlatform.requireSecure().callMethod('remove', alias);
  }

  static async platformName(): Promise<string> {
    try {
      const metrics = await CrossPlatform.windowMetrics();
      const platform = String(metrics['platform'] ?? '');
      if (platform === 'Apple' || platform === '安卓' || platform === '鸿蒙') return platform;
    } catch {}
    for (let attempt = 0; attempt < 5; attempt++) {
      if (CrossPlatform.hasNativeBridge()) {
        const value = await CrossPlatform.requirePlatform().callMethod('platformName');
        return value === 'Apple' ? 'Apple' : '安卓';
      }
      await new Promise<void>(resolve => setTimeout(resolve, 200));
    }
    return '鸿蒙';
  }

  static async windowMetrics(): Promise<Record<string, Object>> {
    if (!CrossPlatform.hasNativeBridge()) return { 'top': 0, 'bottom': 0, 'height': 0, 'keyboard': 0, 'platform': '鸿蒙' };
    const response = await CrossPlatform.requirePlatform().callMethod('windowMetrics');
    let record: Record<string, Object> = {};
    if (response && typeof response === 'object' && !Array.isArray(response)) {
      record = response as Record<string, Object>;
    } else if (typeof response === 'string' && response.length > 0) {
      record = JSON.parse(response) as Record<string, Object>;
    }
    return {
      'top': Number(record['top'] ?? 0) || 0,
      'bottom': Number(record['bottom'] ?? 0) || 0,
      'height': Number(record['height'] ?? 0) || 0,
      'keyboard': Number(record['keyboard'] ?? 0) || 0,
      'platform': String(record['platform'] ?? '')
    };
  }

  static listenNativeEvents(listener: (event: string) => void): void {
    if (!CrossPlatform.hasNativeBridge()) return;
    CrossPlatform.requirePlatform().setMessageListener((message: Record<string, Bridge.T>): Bridge.ResultValue => {
      listener(String(message['event'] ?? ''));
      return { 'ok': true };
    });
  }

  static async systemTheme(): Promise<string> {
    if (!CrossPlatform.hasNativeBridge()) return '';
    const value = await CrossPlatform.requirePlatform().callMethod('systemTheme');
    return value === 'dark' || value === 'light' ? value : '';
  }

  static async showAndroidToast(message: string): Promise<boolean> {
    if (await CrossPlatform.platformName() !== '安卓') return false;
    const result = await CrossPlatform.requirePlatform().callMethod('showToast', message);
    return result === 'ok';
  }

  static async notificationPermission(request: boolean = false): Promise<boolean> {
    if (!CrossPlatform.hasNativeBridge()) return false;
    const bridge = CrossPlatform.requirePlatform();
    if (request) await bridge.callMethod('notificationRequest');
    for (let attempt = 0; attempt < (request ? 300 : 5); attempt++) {
      await new Promise<void>(resolve => setTimeout(resolve, 200));
      const result = await bridge.callMethod('notificationStatus');
      if (result === 'granted') return true;
      if (result === 'denied' || (!request && result === 'unknown')) return false;
    }
    return false;
  }

  static async deliverNotification(id: string, title: string, content: string): Promise<void> {
    const result = await CrossPlatform.requirePlatform().callMethod('notificationDeliver', JSON.stringify({ 'id': id, 'title': title, 'content': content }));
    if (result !== 'ok') throw new Error('系统通知发送失败');
  }

  static async cancelNotification(id: string): Promise<void> {
    if (CrossPlatform.hasNativeBridge()) {
      await CrossPlatform.requirePlatform().callMethod('notificationCancel', id);
    }
  }

  static async clearNotifications(): Promise<void> {
    if (CrossPlatform.hasNativeBridge()) {
      await CrossPlatform.requirePlatform().callMethod('notificationClear');
    }
  }

  static async webCookieSet(url: string, value: string): Promise<void> {
    await CrossPlatform.requirePlatform().callMethod('webCookieSet', url, value);
  }

  static async setSystemBars(dark: boolean, background: string): Promise<void> {
    await CrossPlatform.requirePlatform().callMethod('setSystemBars', dark, background);
  }

  static async notifyAppReady(): Promise<void> {
    if (!CrossPlatform.hasNativeBridge()) return;
    await CrossPlatform.requirePlatform().callMethod('appReady', true);
  }

  static async openUrl(url: string): Promise<void> {
    await CrossPlatform.requirePlatform().callMethod('openUrl', url);
  }

  static async shareText(text: string, title: string): Promise<void> {
    await CrossPlatform.requirePlatform().callMethod('shareText', text, title);
  }

  static async shareFile(path: string, title: string): Promise<void> {
    await CrossPlatform.requirePlatform().callMethod('shareFile', path, title);
  }

  static async saveFile(name: string, data: ArrayBuffer): Promise<string> {
    const response = await CrossPlatform.requirePlatform().callMethod('saveFile', name, data);
    return typeof response === 'string' ? response : '';
  }
}
