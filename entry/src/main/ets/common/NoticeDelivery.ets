import { AppConfig } from './AppConfig';
import { Prefs } from './Prefs';
import { AppState } from '../state/AppState';
import { CrossPlatform } from './CrossPlatform';
import { NoticeItem } from '../model/Models';

// 系统通知在 Android/iOS 通过原生能力扩展。站内通知和未读状态仍完整保留。
export class NoticeDelivery {
  private static pending: Promise<void> = Promise.resolve();

  static init(context: Object): void {}

  static account(): string {
    return JSON.stringify([AppConfig.baseUrl, AppState.I.auth.user?.username ?? '']);
  }

  static async enabled(): Promise<boolean> {
    return await Prefs.getString('local_notice_enabled') === 'true' && await CrossPlatform.notificationPermission();
  }

  static async setEnabled(enabled: boolean): Promise<boolean> {
    const granted = enabled && await CrossPlatform.notificationPermission(true);
    await Prefs.setString('local_notice_enabled', String(granted));
    if (!granted) await CrossPlatform.clearNotifications();
    return granted;
  }

  static sync(items: NoticeItem[]): Promise<void> {
    const revision = AppState.I.sessionRevision;
    const next = NoticeDelivery.pending.then(async () => {
      if (revision !== AppState.I.sessionRevision || !AppState.I.auth.loggedIn) return;
      const ids = items.map(n => n.id).filter(id => Number.isSafeInteger(id) && id > 0 && id <= 2147483647);
      const maxId = ids.reduce((max, id) => Math.max(max, id), 0);
      const marker = await Prefs.getString('local_notice_last_id');
      if (marker && await NoticeDelivery.enabled()) {
        const fresh = items.filter(n => !n.read && ids.includes(n.id) && n.id > Number(marker))
          .sort((a, b) => a.id - b.id);
        for (const item of fresh) {
          if (revision !== AppState.I.sessionRevision) return;
          await CrossPlatform.deliverNotification(String(item.id), item.title || 'Harvest', item.content);
          await Prefs.setString('local_notice_last_id', String(item.id));
        }
      }
      if (revision === AppState.I.sessionRevision && (!marker || maxId > Number(marker))) {
        await Prefs.setString('local_notice_last_id', String(maxId));
      }
    });
    NoticeDelivery.pending = next.catch(() => {});
    return next;
  }

  static async cancel(id: number): Promise<void> {
    await CrossPlatform.cancelNotification(String(id));
  }

  static async clear(): Promise<void> {
    await Prefs.remove('local_notice_last_id');
    await CrossPlatform.clearNotifications();
  }
}
